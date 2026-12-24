// X standard library compatibility layer: Zig OS/platform declarations (module zigostypes)
//
// Shared platform record/choice/alias declarations plus generated declarations
// for Zig 0.17 std.os, std.posix and std.c platform APIs.  Fundamental structs
// (stat, termios, dirent, sigaction, timespec, rlimit, sockaddr, ...) carry
// their real field layouts; enums use real case names.

module zigostypes

record ZigOsType_emscripten {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_FILE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_IPPROTO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_PF {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_S {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_TCSA {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_W {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_dl_phdr_info {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_em_promise_result_t {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_em_settled_result_t {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_fd_t {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_in_port_t {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_rlimit_resource {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_sa_family_t {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_sigval {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_struct__em_promise {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_emscripten_timezone {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_AI {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_ARCH {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_BPF {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_BSDLY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_CAP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_CLD {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_CLOSE_RANGE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_CRDLY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_CSIZE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_EXECVEAT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_EXTA {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_EXTB {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_FFDLY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_FSCONFIG_CMD {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_FSMOUNT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_FSOPEN {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_FSPICK {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_FUTEX2_FLAGS_REQUEUE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_FUTEX2_FLAGS_WAITV {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_FUTEX_COMMAND {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_FUTEX_OP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_FUTEX_WAKE_OP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_FUTEX_WAKE_OP_CMD {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_FUTEX_WAKE_OP_CMP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_F_OWNER {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IFA {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IFF {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IOCTL {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IORING_MSG_RING_COMMAND {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IORING_OP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IORING_REGISTER {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IORING_RESTRICTION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IOSQE_BIT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IOWQ_CATEGORIES {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IO_URING_SOCKET_OP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IPTOS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_ITIMER {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IoUring {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IoUring_BufferGroup {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IoUring_CompletionQueue {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IoUring_ReadBuffer {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IoUring_RecvBuffer {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_IoUring_SubmissionQueue {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_LINUX_REBOOT_CMD {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_LINUX_REBOOT_MAGIC1 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_LINUX_REBOOT_MAGIC2 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_MAP_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_MCL {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_MLOCK {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_MOUNT_ATTR {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_MOVE_MOUNT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_MREMAP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_NLDLY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_P {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_PERF_COUNT_HW_CACHE_OP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_PERF_COUNT_HW_CACHE_RESULT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_PERF_COUNT_SW {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_PERF_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_RENAME {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_S {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_SC {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_SECCOMP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_SER_ISO7816 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_STATX_ATTR {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_Statx {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_Sysinfo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_TABDLY_XTABS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_TCSA {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_TFD_TIMER {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_TIMER {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_TIMERFD_CLOCK {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_TP_STATUS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_TcpRepairOption {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_V {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_VDSO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_VTDLY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_W {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_XATTR_CAPS_SZ {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_AttachType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_Attr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_BtfLoadAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_Cmd {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_EnableStatsAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_GetIdAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_Helper {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_InfoAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_Insn {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_Insn_AluOp {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_Insn_JmpOp {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_Insn_Reg {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_IterCreateAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_LinkCreateAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_LinkUpdateAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_Log {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_MapBatchAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_MapCreateAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_MapElemAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_MapType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_ObjAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_ProgAttachAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_ProgLoadAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_ProgType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_QueryAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_RawTracepointAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_TaskFdQueryAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_TestRunAttr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_Array {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_DeclTag {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_Enum {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_Enum64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_FuncLinkage {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_Header {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_IntInfo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_Kind {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_Member {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_Param {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_Type {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_Var {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_VarLinkage {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_VarSecInfo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_btf_ext {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_BTFPtr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_BinPrm {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_BpfDynPtr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_BpfRedirNeigh {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_BpfSock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_BpfSockAddr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_BpfSockOps {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_BpfTimer {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_Cgroup {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_FibLookup {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_File {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_Inode {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_IpHdr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_Ipv6Hdr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_MapDef {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_MpTcpSock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_Path {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_PerfEventData {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_PerfEventValue {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_PidNsInfo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_SeqFile {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_SkBuff {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_SkMsgMd {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_SkReusePortMd {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_Sock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_SockOps {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_SockTuple {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_Socket {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_SpinLock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_SysCtl {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_Task {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_Tcp6Sock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_TcpRequestSock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_TcpSock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_TcpTimewaitSock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_TunnelKey {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_Udp6Sock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_UnixSock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_XdpMd {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_XfrmState {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_bpf_kern_helpers {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_cache_stat {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_cache_stat_range {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_cmsghdr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_dl_phdr_info {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_epoll_data {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_epoll_event {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_f_owner_ex {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_fanotify_EVENT_INFO_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_fanotify_InitFlags {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_fanotify_MarkFlags {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_fanotify_MarkMask {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_fanotify_event_info_fid {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_fanotify_event_info_header {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_fanotify_response {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_futex2_waitone {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_futex_param4 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_getauxval {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_ifinfomsg {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_ifmap {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_ifreq {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_in6_pktinfo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_in_pktinfo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_inotify_event {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_cqring_offsets {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_sqring_offsets {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_buf {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_buf_ring {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_cqe {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_file_index_range {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_files_update {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_getevents_arg {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_napi {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_notification_register {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_notification_slot {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_params {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_probe {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_probe_op {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_recvmsg_out {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_restriction {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_rsrc_register {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_rsrc_update {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_rsrc_update2 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_sqe {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_io_uring_sync_cancel_reg {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_ioctl_Request {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_itimerspec {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_kernel_fsid_t {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_ltchars {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_mmsghdr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_msghdr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_msghdr_const {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_nlmsghdr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_perf_event_attr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_perf_event_header {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_perf_event_mmap_page {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_prctl_mm_map {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_riscv_hwprobe {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_rlimit_resource {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_rtnl_link_ifmap {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_rtnl_link_stats {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_rtnl_link_stats64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_sched_attr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_sched_param {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_seccomp_data {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_seccomp_notif {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_seccomp_notif_addfd {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_seccomp_notif_resp {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_seccomp_notif_sizes {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_serial_iso7816 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_serial_rs485 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_sgttyb {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_signalfd_siginfo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_sigval {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_sockaddr_ll {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_sockaddr_nl {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_sockaddr_vm {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_sockaddr_xdp {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_socket_t {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_speed_t_EXTA {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_speed_t_EXTB {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_statx_timestamp {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscall_arg_t {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_Alpha {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_Arc {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_Arm {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_Arm64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_CSky {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_Hexagon {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_Hppa {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_Hppa64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_LoongArch32 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_LoongArch64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_M68k {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_Microblaze {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_MipsN32 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_MipsN64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_MipsO32 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_OpenRisc {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_PowerPC {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_PowerPC64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_RiscV32 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_RiscV64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_S390x {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_Sh {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_Sparc {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_Sparc64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_X32 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_X64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_X86 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_syscalls_Xtensa {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tchars {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tcp_fastopen_client_fail {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tcp_repair_opt {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tcp_repair_window {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_termio {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_time_t {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_timezone {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tls {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tpacket3_hdr {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tpacket_bd_header_u {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tpacket_bd_ts {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tpacket_block_desc {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tpacket_hdr_v1 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tpacket_hdr_variant1 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tpacket_req3 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tpacket_stats_v3 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_tpacket_versions {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_vfs_cap_data {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_xdp_desc {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_xdp_mmap_offsets {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_xdp_options {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_xdp_ring_offset {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_xdp_statistics {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_linux_xdp_umem_reg {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_plan9 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_plan9_AccessMode {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_plan9_SYS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_plan9_Tos {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_plan9_syscall_bits {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_DevicePath {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_Event {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_FileHandle {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_Guid {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_IpAddress {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_Ipv4Address {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_Ipv6Address {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_MacAddress {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_Status {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_TimeCapabilities {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_cc {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_hii {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_hii_NarrowGlyph {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_hii_NarrowGlyphAttributes {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_hii_PackageList {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_hii_SimplifiedFontPackage {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_hii_StringPackage {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_hii_WideGlyph {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_hii_WideGlyphAttributes {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_pool_allocator {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_AbsolutePointer {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_BlockIo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_DevicePath {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_File {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_GraphicsOutput {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_HiiDatabase {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_HiiPopup {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_Ip6 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_Ip6Config {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_LoadedImage {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_ManagedNetwork {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_Rng {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_SerialIo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_ServiceBinding {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_ShellParameters {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_SimpleFileSystem {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_SimpleNetwork {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_SimplePointer {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_SimpleTextInput {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_SimpleTextInputEx {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_SimpleTextOutput {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_Udp6 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_edid {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_edid_Override {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_edid_Override_Attributes {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_protocol_edid_Override_Edid {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_raw_pool_allocator {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_AllocateLocation {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_AllocateType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_BootServices {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_CapsuleHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_ConfigurationTable {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_InterfaceType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_LocateSearch {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_LocateSearchType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_MemoryDescriptor {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_MemoryDescriptorAttribute {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_MemoryDescriptorIterator {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_MemoryMapInfo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_MemoryMapKey {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_MemoryMapSlice {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_MemoryType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_OpenProtocolArgs {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_OpenProtocolAttributes {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_OpenProtocolAttributes_Bits {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_ProtocolInformationEntry {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_ResetType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_RuntimeServices {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_SystemTable {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_TableHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_TimerDelay {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_uefi_tables_UefiCapsuleBlockDescriptor {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_wasi {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ACCESS_MASK_Generic {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ACCESS_MASK_Specific_File_Directory {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ACCESS_MASK_Specific_File_Pipe {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ACCESS_MASK_Specific_Key_EXECUTE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ACCESS_MASK_Standard_Rights_ALL {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ACTIVATION_CONTEXT_DATA {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_ACCEPT_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_DEFER_ACCEPT_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_ENDPOINT_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_GUARANTEE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_HANDLE_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_INFORMATION_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_LISTEN_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_LISTEN_RESPONSE_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_Mutability {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_OPEN_PACKET_FULL_EA_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_QUEUE_APC_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_RECEIVE_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_RECV_DATAGRAM_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_RECV_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_SEND_DATAGRAM_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_SEND_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_SOCKOPT_INFO_UNIX_PATH {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_AFD_SUPER_ACCEPT_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ALTERNATIVE_ARCHITECTURE_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ASSEMBLY_STORAGE_MAP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_COLORREF {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CONDITION_VARIABLE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CONSOLE_USER_IO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CONSOLE_USER_IO_Header {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CONSOLE_USER_IO_INFO_SCREEN_BUFFER {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CONSOLE_USER_IO_InputBuffer {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CONSOLE_USER_IO_Operation {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CONSOLE_USER_IO_OutputBuffer {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CONTEXT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_COORD {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CTL_CODE_FILE_ACCESS_SPECIAL {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CTL_CODE_FILE_DEVICE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CTL_CODE_METHOD {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CURDIR {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_CreateProcessFlags {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_DEVICE_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_DNS_ADDR_ARRAY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_DNS_CUSTOM_SERVER_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_DNS_FREE_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_DNS_INTERFACE_SETTINGS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_DNS_QUERY_CANCEL {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_DNS_QUERY_REQUEST {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_DNS_QUERY_REQUEST__ {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_DNS_QUERY_RESULT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_DNS_SECTION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_DNS_STATUS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_DWORD_PTR {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ERESOURCE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_EVENT_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_EXCEPTION_POINTERS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_EXCEPTION_RECORD {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_EXCEPTION_REGISTRATION_RECORD {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FARPROC {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_ACCESS_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_ALIGNMENT_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_ALL_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_ATTRIBUTE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_ATTRIBUTE_TAG_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_BASIC_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_DISPOSITION_INFORMATION_EX {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_EA_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_END_OF_FILE_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_FS_DEVICE_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_FS_VOLUME_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_FULL_EA_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_INTERNAL_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_MODE_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_NAME_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_NOTIFY_CHANGE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_NOTIFY_EXTENDED_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_NOTIFY_FULL_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_NOTIFY_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_PIPE_CONFIGURATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_PIPE_END {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_PIPE_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_PIPE_LOCAL_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_PIPE_REMOTE_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_PIPE_STATE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_PIPE_WAIT_FOR_BUFFER {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_POSITION_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_RENAME_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_STANDARD_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILETIME {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_BOTH_DIRECTORY_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_BOTH_DIR_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FILE_DIRECTORY_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FLOATING_SAVE_AREA {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_FLS_CALLBACK_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_GUID {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_HBRUSH {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_HCRYPTPROV {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_HCURSOR {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_HDC {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_HEAP_FLAGS_ALLOCATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_HEAP_RTL_PARAMETERS_SEGMENT_MEMORY_SOURCE_VA_CALLBACKS_MEMORY_INFO_CLASS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_HEAP_RTL_PARAMETERS_SEGMENT_VERSION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_HGLRC {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_HICON {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_HKEY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_HMENU {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_IMAGE_TLS_DIRECTORY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_IMAGE_TLS_DIRECTORY32 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_IMAGE_TLS_DIRECTORY64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_INIT_ONCE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_INIT_ONCE_STATIC_INIT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_IO_REPARSE_TAG {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_IO_STATUS_BLOCK {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_KERNEL_USER_TIMES {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_KEY_VALUE_PARTIAL_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_KNONVOLATILE_CONTEXT_POINTERS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_KUSER_SHARED_DATA {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LANG {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LDR_DATA_TABLE_ENTRY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LDR_DLL_NOTIFICATION_COOKIE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LDR_DLL_NOTIFICATION_DATA_LOADED {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LDR_DLL_NOTIFICATION_DATA_UNLOADED {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LDR_DLL_NOTIFICATION_REASON {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LDR_DLL_NOTIFICATION_REGISTER {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LDR_GET_DLL_HANDLE_EX {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LDR_GET_PROCEDURE_ADDRESS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LDR_LOAD {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LIST_ENTRY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LOGICAL {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LPARAM {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_LSTATUS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_M128A {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_MEM_ALLOCATE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_MEM_FREE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_MEM_MAP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_MEM_UNMAP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_MEMORY_RANGE_ENTRY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_MODULEINFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_MOUNTMGR_MOUNT_POINT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_MOUNTMGR_MOUNT_POINTS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_MOUNTMGR_TARGET_NAME {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_MOUNTMGR_VOLUME_PATHS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_MOUNT_POINT_REPARSE_BUFFER {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_NEON128 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_NET_IFINDEX {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_NET_LUID {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_NTSTATUS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_NT_PRODUCT_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_NT_TIB {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_OBJECT_BASIC_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_OBJECT_HANDLE_FLAG {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_OBJECT_NAME_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_OSVERSIONINFOW {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_PAGE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_PEB {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_PEB_LDR_DATA {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_PF {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_PROC {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_PROCESS_BASIC_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_PROCESS_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_PROCESS_VM_COUNTERS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_PS_ATTRIBUTE_LIST {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_PS_ATTRIBUTE_NUM {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_PS_ATTRIBUTE_Type {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_REG_LoadOptions {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_REG_OpenOptions {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_REGSAM {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_REPARSE_DATA_BUFFER {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_RTL_BITMAP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_RTL_CRITICAL_SECTION_DEBUG {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_RTL_DRIVE_LETTER_CURDIR {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_RTL_OSVERSIONINFOW {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_RTL_QUERY_REGISTRY_TABLE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_RTL_RUN_ONCE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_RTL_USER_PROCESS_PARAMETERS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_RUNTIME_FUNCTION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_SECTION_INHERIT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_SRWLOCK {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_STARTUPINFOW {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_SUBLANG {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_SYMBOLIC_LINK_REPARSE_BUFFER {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_SYSTEM_BASIC_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_SYSTEM_INFORMATION_CLASS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_ADDRESS_IP {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_ADDRESS_IP6 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_ADDRESS_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_CONNECTION_CONTEXT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_CONNECTION_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_RECEIVE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_REQUEST_ACCEPT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_REQUEST_ASSOCIATE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_REQUEST_CONNECT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_REQUEST_DISCONNECT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_REQUEST_LISTEN {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_REQUEST_RECEIVE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_REQUEST_SEND {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_REQUEST_SEND_DATAGRAM {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_REQUEST_STATUS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_SEND {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TDI_STATUS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TEB {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_THREAD_BASIC_INFORMATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_THREAD_StackSize {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_TIMER_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_UNWIND_HISTORY_TABLE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_UNWIND_HISTORY_TABLE_ENTRY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_VIRTUAL_MEMORY_MEMORY_PREFETCH_INFORMATION_VM_PREFETCH {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_WAIT_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_Win32Error {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_XMM_SAVE_AREA32 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_XSTATE_CONFIGURATION {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_XSTATE_FEATURE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_CHAIN_CONTEXT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_CHAIN_PARA {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_CHAIN_POLICY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_CHAIN_POLICY_FLAG {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_CHAIN_POLICY_PARA {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_CHAIN_POLICY_STATUS {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_CHAIN_USAGE_MATCH_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_CLOSE_STORE_FLAG {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_CONTEXT {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_ENHKEY_USAGE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_INFO {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_STORE_ADD {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_STORE_FLAG {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CERT_STORE_PROV {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_CTL_USAGE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_ENCODING_TYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_HCERTCHAINENGINE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_HCERTSTORE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_HCRYPTPROV_LEGACY {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_crypt32_HTTPSPolicyCallbackData_AUTHTYPE {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_kernel32 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_nls {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ntdll {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_va_list {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ws2_32 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ws2_32_FLOWSPEC {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOsType_windows_ws2_32_sockproto {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

choice ZigOsChoice_emscripten_MADV {
    cold,
    dodump,
    dofork,
    dontdump,
    dontfork,
    dontneed,
    free,
    hugepage,
    hwpoison,
    keeponfork,
    mergeable,
    nohugepage,
    normal,
    pageout,
    random,
    remove,
    sequential,
    soft_offline,
    unmergeable,
    willneed,
    wipeonfork
}

choice ZigOsChoice_emscripten_MSF {
    async,
    invalidate,
    sync
}

choice ZigOsChoice_emscripten_PROMISE {
    fulfill,
    match,
    match_release,
    reject
}

choice ZigOsChoice_emscripten_RLIM {
    infinity,
    saved_cur,
    saved_max
}

choice ZigOsChoice_emscripten_SA {
    nocldstop,
    nocldwait,
    nodefer,
    onstack,
    resethand,
    restart,
    restorer,
    siginfo
}

choice ZigOsChoice_emscripten_SO {
    acceptconn,
    attach_bpf,
    attach_filter,
    attach_reuseport_cbpf,
    attach_reuseport_ebpf,
    bindtodevice,
    bindtoifindex,
    bpf_extensions,
    broadcast,
    bsdcompat,
    busy_poll,
    cnx_advice,
    cookie,
    debug,
    detach_bpf,
    detach_filter,
    detach_reuseport_bpf,
    domain,
    dontroute,
    error,
    get_filter,
    incoming_cpu,
    incoming_napi_id,
    keepalive,
    linger,
    lock_filter,
    mark,
    max_pacing_rate,
    meminfo,
    nofcs,
    no_check,
    oobinline,
    passcred,
    passsec,
    peek_off,
    peercred,
    peergroups,
    peername,
    peersec,
    priority,
    protocol,
    rcvbuf,
    rcvbufforce,
    rcvlowat,
    rcvtimeo,
    rcvtimeo_new,
    reuseaddr,
    reuseport,
    rxq_ovfl,
    security_authentication,
    security_encryption_network,
    security_encryption_transport,
    select_err_queue,
    sndbuf,
    sndbufforce,
    sndlowat,
    sndtimeo,
    sndtimeo_new,
    timestamping_new,
    timestamping_old,
    timestampns_new,
    timestampns_old,
    timestamp_new,
    timestamp_old,
    txtime,
    type,
    wifi_status,
    zerocopy
}

choice ZigOsChoice_emscripten_SOL {
    aal,
    alg,
    atm,
    bluetooth,
    caif,
    dccp,
    decnet,
    icmpv6,
    ip,
    ipv6,
    irda,
    iucv,
    kcm,
    llc,
    netbeui,
    netlink,
    nfc,
    packet,
    pnpipe,
    pppol2tp,
    raw,
    rds,
    rxrpc,
    socket,
    tipc,
    tls,
    x25,
    xdp
}

choice ZigOsChoice_emscripten_TCP {
    cc_info,
    cm_inq,
    congestion,
    cork,
    defer_accept,
    fastopen,
    fastopen_connect,
    fastopen_key,
    fastopen_no_cookie,
    info,
    inq,
    keepcnt,
    keepidle,
    keepintvl,
    linger2,
    maxseg,
    md5sig,
    md5sig_ext,
    nodelay,
    notsent_lowat,
    queue_seq,
    quickack,
    repair,
    repair_off,
    repair_off_no_wp,
    repair_on,
    repair_options,
    repair_queue,
    repair_window,
    saved_syn,
    save_syn,
    syncnt,
    thin_dupack,
    thin_linear_timeouts,
    timestamp,
    tx_delay,
    ulp,
    user_timeout,
    window_clamp,
    zerocopy_receive
}

choice ZigOsChoice_emscripten_TIMING {
    raf,
    setimmediate,
    settimeout
}

choice ZigOsChoice_emscripten_UTIME {
    now,
    omit
}

choice ZigOsChoice_linux__ {
    aes,
    arch_2_07,
    arch_3_00,
    arch_3_1,
    arch_3_2,
    crc32,
    darn,
    dmf,
    dscr,
    ebb,
    fsgsbase,
    has_ieee128,
    htm,
    htm_nosc,
    htm_no_suspend,
    isel,
    mma,
    pmull,
    ring3mwait,
    sb,
    scv,
    sha1,
    sha2,
    ssbs,
    tar,
    vec_crypto
}

choice ZigOsChoice_linux_AUDIT {
    arch
}

choice ZigOsChoice_linux_AUDIT_ARCH {
    current
}

choice ZigOsChoice_linux_CLONE {
    child_cleartid,
    child_settid,
    clear_sighand,
    detached,
    files,
    fs,
    into_cgroup,
    io,
    newcgroup,
    newipc,
    newnet,
    newns,
    newpid,
    newtime,
    newuser,
    newuts,
    parent,
    parent_settid,
    pidfd,
    ptrace,
    settls,
    sighand,
    sysvsem,
    thread,
    untraced,
    vfork,
    vm
}

choice ZigOsChoice_linux_EFD {
    cloexec,
    nonblock,
    semaphore
}

choice ZigOsChoice_linux_EPOLL {
    cloexec,
    ctl_add,
    ctl_del,
    ctl_mod,
    err,
    et,
    exclusive,
    hup,
    in_case,
    msg,
    oneshot,
    out,
    pri,
    rdband,
    rdhup,
    rdnorm,
    wakeup,
    wrband,
    wrnorm
}

choice ZigOsChoice_linux_ETH {
    alen,
    data_len,
    fcs_len,
    frame_len,
    hlen,
    max_mtu,
    min_mtu,
    p,
    tlen,
    zlen
}

choice ZigOsChoice_linux_ETH_P {
    aarp,
    af_iucv,
    all,
    aoe,
    arcnet,
    arp,
    atalk,
    atmfate,
    atmmpoa,
    ax25,
    batman,
    bpq,
    caif,
    can,
    canfd,
    canxl,
    cfm,
    control,
    cust,
    ddcmp,
    dec,
    diag,
    dna_dl,
    dna_rc,
    dna_rt,
    dsa,
    dsa_8021q,
    dsa_a5psw,
    econet,
    edsa,
    erspan,
    erspan2,
    ethercat,
    fcoe,
    fip,
    hdlc,
    hsr,
    iboe,
    ieee802154,
    ieeepup,
    ieeepupat,
    ife,
    ip,
    ipv6,
    ipx,
    irda,
    lat,
    link_ctl,
    lldp,
    localtalk,
    loop_case,
    loopback,
    macsec,
    map,
    mctp,
    mobitex,
    mpls_mc,
    mpls_uc,
    mrp,
    mvrp,
    ncsi,
    nsh,
    pae,
    pause,
    phonet,
    ppptalk,
    ppp_disc,
    ppp_mp,
    ppp_ses,
    preauth,
    profinet,
    prp,
    pup,
    pupat,
    p_8021q,
    qinq1,
    qinq2,
    qinq3,
    rarp,
    realtek,
    sca,
    slow,
    snap,
    tdls,
    teb,
    tipc,
    trailer,
    tr_802_2,
    tsn,
    wan_ppp,
    wccp,
    x25,
    xdsa
}

choice ZigOsChoice_linux_FALLOC {
    fl_collapse_range,
    fl_insert_range,
    fl_keep_size,
    fl_no_hide_stale,
    fl_punch_hole,
    fl_unshare_range,
    fl_zero_range
}

choice ZigOsChoice_linux_HWCAP {
    aes,
    asimd,
    asimddp,
    asimdfhm,
    asimdhp,
    asimdrdm,
    atomics,
    cmpbr,
    cpuid,
    crc32,
    dcpop,
    dit,
    evtstrm,
    f8mm4,
    f8mm8,
    fcma,
    flagm,
    fp,
    fphp,
    fprcvt,
    gcs,
    ilrcpc,
    jscvt,
    lrcpc,
    paca,
    pacg,
    pmull,
    sb,
    sha1,
    sha2,
    sha3,
    sha512,
    sm3,
    sm4,
    sme2p2,
    sme_aes,
    sme_sbitperm,
    sme_sfexpa,
    sme_smop4,
    sme_stmop,
    ssbs,
    sve,
    sve2p2,
    sve_aes2,
    sve_bfscale,
    sve_eltperm,
    sve_f16mm,
    uscat
}

choice ZigOsChoice_linux_HWCAP__ {
    afp,
    bf16,
    bti,
    cssc,
    dcpodp,
    dgh,
    ebf16,
    ecv,
    f16f32dot,
    f16f32mm,
    f16mm,
    f8cvt,
    f8dp2,
    f8dp4,
    f8e4m3,
    f8e5m2,
    f8fma,
    faminmax,
    flagm2,
    fpmr,
    frint,
    hbc,
    i8mm,
    lrcpc3,
    ls64,
    lse128,
    lsfe,
    lut,
    mops,
    mte,
    mte3,
    mte_far,
    mte_store_only,
    poe,
    rng,
    rpres,
    rprfm,
    sme,
    sme2,
    sme2p1,
    sme2p3,
    sme_b16b16,
    sme_b16f32,
    sme_bi32i32,
    sme_f16f16,
    sme_f16f32,
    sme_f32f32,
    sme_f64f64,
    sme_f8f16,
    sme_f8f32,
    sme_fa64,
    sme_i16i32,
    sme_i16i64,
    sme_i8i32,
    sme_lut6,
    sme_lutv2,
    sme_sf8dp2,
    sme_sf8dp4,
    sme_sf8fma,
    sve2,
    sve2p1,
    sve2p3,
    sveaes,
    svebf16,
    svebitperm,
    svef32mm,
    svef64mm,
    svei8mm,
    svepmull,
    svesha3,
    svesm4,
    sve_b16b16,
    sve_b16mm,
    sve_ebf16,
    sve_lut6,
    wfxt
}

choice ZigOsChoice_linux_IFLA {
    target_netnsid
}

choice ZigOsChoice_linux_IN {
    access,
    all_events,
    attrib,
    cloexec,
    close,
    close_nowrite,
    close_write,
    create,
    delete,
    delete_self,
    dont_follow,
    excl_unlink,
    ignored,
    isdir,
    mask_add,
    mask_create,
    modify,
    move,
    moved_from,
    moved_to,
    move_self,
    nonblock,
    oneshot,
    onlydir,
    open,
    q_overflow,
    unmount
}

choice ZigOsChoice_linux_IP {
    add_membership,
    add_source_membership,
    bind_address_no_port,
    block_source,
    checksum,
    default_multicast_loop,
    default_multicast_ttl,
    drop_membership,
    drop_source_membership,
    freebind,
    hdrincl,
    ipsec_policy,
    max_memberships,
    minttl,
    msfilter,
    mtu,
    mtu_discover,
    multicast_all,
    multicast_if,
    multicast_loop,
    multicast_ttl,
    nodefrag,
    options,
    origdstaddr,
    passsec,
    pktinfo,
    pktoptions,
    pmtudisc,
    pmtudisc_do,
    pmtudisc_dont,
    pmtudisc_interface,
    pmtudisc_omit,
    pmtudisc_probe,
    pmtudisc_want,
    recverr,
    recvfragsize,
    recvopts,
    recvorigdstaddr,
    recvretopts,
    recvtos,
    recvttl,
    retopts,
    router_alert,
    tos,
    transparent,
    ttl,
    unblock_source,
    unicast_if,
    xfrm_policy
}

choice ZigOsChoice_linux_IPPROTO {
    ah,
    beetph,
    comp,
    dccp,
    dstopts,
    egp,
    encap,
    esp,
    fragment,
    gre,
    hopopts,
    icmp,
    icmpv6,
    idp,
    igmp,
    ip,
    ipip,
    ipv6,
    max,
    mh,
    mpls,
    mtp,
    none_case,
    pim,
    pup,
    raw,
    routing,
    rsvp,
    sctp,
    tcp,
    tp,
    udp,
    udplite
}

choice ZigOsChoice_linux_IPV6 {
    addrform,
    addr_preferences,
    add_membership,
    authhdr,
    autoflowlabel,
    checksum,
    dontfrag,
    drop_membership,
    dstopts,
    flowinfo,
    flowinfo_send,
    flowlabel_mgr,
    freebind,
    hdrincl,
    hoplimit,
    hopopts,
    ipsec_policy,
    join_anycast,
    leave_anycast,
    minhopcount,
    mtu,
    mtu_discover,
    multicast_hops,
    multicast_if,
    multicast_loop,
    nexthop,
    origdstaddr,
    pathmtu,
    pktinfo,
    pmtudisc_do,
    pmtudisc_dont,
    pmtudisc_interface,
    pmtudisc_omit,
    pmtudisc_probe,
    pmtudisc_want,
    prefer_src_cga,
    prefer_src_coa,
    prefer_src_home,
    prefer_src_noncga,
    prefer_src_public,
    prefer_src_pubtmp_default,
    prefer_src_tmp,
    recvdstopts,
    recverr,
    recvfragsize,
    recvhoplimit,
    recvhopopts,
    recvorigdstaddr,
    recvpathmtu,
    recvpktinfo,
    recvrthdr,
    recvtclass,
    router_alert,
    rthdr,
    rthdrdstopts,
    tclass,
    transparent,
    unicast_hops,
    unicast_if,
    v6only,
    xfrm_policy
}

choice ZigOsChoice_linux_LINUX_REBOOT {
    cmd,
    magic1,
    magic2
}

choice ZigOsChoice_linux_MADV {
    cold,
    dodump,
    dofork,
    dontdump,
    dontfork,
    dontneed,
    free,
    hugepage,
    hwpoison,
    keeponfork,
    mergeable,
    nohugepage,
    normal,
    pageout,
    random,
    remove,
    sequential,
    soft_offline,
    unmergeable,
    willneed,
    wipeonfork
}

choice ZigOsChoice_linux_MFD {
    allow_sealing,
    all_flags,
    cloexec,
    hugetlb,
    huge_16gb,
    huge_16mb,
    huge_1gb,
    huge_1mb,
    huge_256mb,
    huge_2gb,
    huge_2mb,
    huge_32mb,
    huge_512kb,
    huge_512mb,
    huge_64kb,
    huge_8mb,
    huge_mask,
    huge_shift
}

choice ZigOsChoice_linux_MNT {
    detach,
    expire,
    force
}

choice ZigOsChoice_linux_MS {
    active,
    bind,
    born,
    dirsync,
    i_version,
    kernmount,
    lazytime,
    mandlock,
    mgc_msk,
    mgc_val,
    move,
    noatime,
    nodev,
    nodiratime,
    noexec,
    noremotelock,
    nosec,
    nosuid,
    nouser,
    posixacl,
    private,
    rdonly,
    rec,
    relatime,
    remount,
    rmt_mask,
    shared,
    silent,
    slave,
    strictatime,
    synchronous,
    unbindable
}

choice ZigOsChoice_linux_MSF {
    async,
    invalidate,
    sync
}

choice ZigOsChoice_linux_NETLINK {
    audit,
    connector,
    crypto,
    dnrtmsg,
    ecryptfs,
    fib_lookup,
    firewall,
    generic,
    ip6_fw,
    iscsi,
    kobject_uevent,
    netfilter,
    nflog,
    rdma,
    route,
    scsitransport,
    selinux,
    smc,
    sock_diag,
    unused,
    usersock,
    xfrm
}

choice ZigOsChoice_linux_NetlinkMessageType {
    min_type
}

choice ZigOsChoice_linux_PACKET {
    add_membership,
    auxdata,
    broadcast,
    copy_thresh,
    drop_membership,
    fanout,
    fanout_cbpf,
    fanout_cpu,
    fanout_data,
    fanout_ebpf,
    fanout_flag_defrag,
    fanout_flag_ignore_outgoing,
    fanout_flag_rollover,
    fanout_flag_uniqueid,
    fanout_hash,
    fanout_lb,
    fanout_qm,
    fanout_rnd,
    fanout_rollover,
    hdrlen,
    host,
    ignore_outgoing,
    kernel,
    loopback,
    loss,
    multicast,
    origdev,
    otherhost,
    outgoing,
    qdisc_bypass,
    recv_output,
    reserve,
    rollover_stats,
    rx_ring,
    statistics,
    timestamp,
    tx_has_off,
    tx_ring,
    tx_timestamp,
    user,
    version,
    vnet_hdr,
    vnet_hdr_sz
}

choice ZigOsChoice_linux_PERF {
    count,
    event_ioc,
    flag,
    ioc_flag_group,
    record_case,
    sample,
    type
}

choice ZigOsChoice_linux_PERF_COUNT {
    hw,
    sw
}

choice ZigOsChoice_linux_PERF_COUNT_HW {
    cache
}

choice ZigOsChoice_linux_PERF_COUNT_HW_CACHE {
    op,
    result
}

choice ZigOsChoice_linux_PERF_EVENT_IOC {
    disable,
    enable,
    id,
    modify_attributes,
    pause_output,
    period,
    query_bpf,
    refresh,
    reset,
    set_bpf,
    set_filter,
    set_output
}

choice ZigOsChoice_linux_PERF_FLAG {
    fd_cloexec,
    fd_no_group,
    fd_output,
    pid_cgroup
}

choice ZigOsChoice_linux_PERF_RECORD {
    cpu_mode
}

choice ZigOsChoice_linux_PERF_SAMPLE {
    addr,
    branch,
    branch_stack,
    callchain,
    cpu,
    data_src,
    id,
    identifier,
    ip,
    max,
    period,
    phys_addr,
    raw,
    read,
    regs_intr,
    regs_user,
    stack_user,
    stream_id,
    tid,
    time,
    transaction,
    weight
}

choice ZigOsChoice_linux_PERF_SAMPLE_BRANCH {
    abort_tx,
    any_case,
    any_call,
    any_return,
    call,
    call_stack,
    cond,
    hv,
    ind_call,
    ind_jump,
    in_tx,
    kernel,
    max,
    no_cycles,
    no_flags,
    no_tx,
    type_save,
    user
}

choice ZigOsChoice_linux_PF {
    alg,
    appletalk,
    ash,
    atmpvc,
    atmsvc,
    ax25,
    bluetooth,
    bridge,
    caif,
    can,
    decnet,
    econet,
    file,
    ib,
    ieee802154,
    inet,
    inet6,
    ipx,
    irda,
    isdn,
    iucv,
    kcm,
    key,
    llc,
    local,
    max,
    mpls,
    netbeui,
    netlink,
    netrom,
    nfc,
    packet,
    phonet,
    pppox,
    qipcrtr,
    rds,
    rose,
    route,
    rxrpc,
    security,
    smc,
    sna,
    tipc,
    unix,
    unspec,
    vsock,
    wanpipe,
    x25,
    xdp
}

choice ZigOsChoice_linux_POSIX_FADV {
    dontneed,
    noreuse,
    normal,
    random,
    sequential,
    willneed
}

choice ZigOsChoice_linux_PR {
    cap_ambient_clear_all,
    cap_ambient_is_set,
    cap_ambient_lower,
    cap_ambient_raise,
    endian_big,
    endian_little,
    endian_ppc_little,
    fpemu_noprint,
    fpemu_sigfpe,
    fp_exc_async,
    fp_exc_disabled,
    fp_exc_div,
    fp_exc_inv,
    fp_exc_nonrecov,
    fp_exc_ovf,
    fp_exc_precise,
    fp_exc_res,
    fp_exc_sw_enable,
    fp_exc_und,
    fp_mode_fr,
    fp_mode_fre,
    mce_kill_clear,
    mce_kill_default,
    mce_kill_early,
    mce_kill_late,
    mce_kill_set,
    set_mm_arg_end,
    set_mm_arg_start,
    set_mm_auxv,
    set_mm_brk,
    set_mm_end_code,
    set_mm_end_data,
    set_mm_env_end,
    set_mm_env_start,
    set_mm_exe_file,
    set_mm_map,
    set_mm_map_size,
    set_mm_start_brk,
    set_mm_start_code,
    set_mm_start_data,
    set_mm_start_stack,
    set_ptracer_any,
    spec_disable,
    spec_enable,
    spec_force_disable,
    spec_not_affected,
    spec_prctl,
    spec_store_bypass,
    sve_set_vl_onexec,
    sve_vl_inherit,
    sve_vl_len_mask,
    timing_statistical,
    timing_timestamp,
    tsc_enable,
    tsc_sigsegv,
    unalign_noprint,
    unalign_sigbus
}

choice ZigOsChoice_linux_PTRACE {
    attach,
    cont,
    detach,
    event,
    geteventmsg,
    getfpregs,
    getfpxregs,
    getregs,
    getregset,
    getsiginfo,
    getsigmask,
    get_syscall_info,
    interrupt,
    kill,
    listen,
    o,
    peekdata,
    peeksiginfo,
    peektext,
    peekuser,
    pokedata,
    poketext,
    pokeuser,
    seccomp_get_filter,
    seccomp_get_metadata,
    seize,
    setfpregs,
    setfpxregs,
    setoptions,
    setregs,
    setregset,
    setsiginfo,
    setsigmask,
    singlestep,
    syscall,
    traceme
}

choice ZigOsChoice_linux_PTRACE_EVENT {
    clone,
    exec,
    exit,
    fork,
    seccomp,
    stop,
    vfork,
    vfork_done
}

choice ZigOsChoice_linux_PTRACE_O {
    exitkill,
    mask,
    suspend_seccomp,
    traceclone,
    traceexec,
    traceexit,
    tracefork,
    traceseccomp,
    tracesysgood,
    tracevfork,
    tracevforkdone
}

choice ZigOsChoice_linux_RISCV_HWPROBE {
    base_behavior_ima,
    flags_which_cpus,
    ima_ext_0,
    ima_ext_1_ext_zicfiss,
    key,
    mips_vendor_ext_xmipsexectl,
    misaligned_scalar,
    misaligned_vector,
    sifive_vendor_ext
}

choice ZigOsChoice_linux_RISCV_HWPROBE_IMA_EXT_0 {
    ext_supm,
    ext_zaamo,
    ext_zabha,
    ext_zacas,
    ext_zalasr,
    ext_zalrsc,
    ext_zawrs,
    ext_zba,
    ext_zbb,
    ext_zbc,
    ext_zbkb,
    ext_zbkc,
    ext_zbkx,
    ext_zbs,
    ext_zca,
    ext_zcb,
    ext_zcd,
    ext_zcf,
    ext_zclsd,
    ext_zcmop,
    ext_zfa,
    ext_zfbfmin,
    ext_zfh,
    ext_zfhmin,
    ext_zicbom,
    ext_zicbop,
    ext_zicboz,
    ext_zicfilp,
    ext_zicntr,
    ext_zicond,
    ext_zihintntl,
    ext_zihintpause,
    ext_zihpm,
    ext_zilsd,
    ext_zimop,
    ext_zknd,
    ext_zkne,
    ext_zknh,
    ext_zksed,
    ext_zksh,
    ext_zkt,
    ext_ztso,
    ext_zvbb,
    ext_zvbc,
    ext_zve32f,
    ext_zve32x,
    ext_zve64d,
    ext_zve64f,
    ext_zve64x,
    ext_zvfbfmin,
    ext_zvfbfwma,
    ext_zvfh,
    ext_zvfhmin,
    ext_zvkb,
    ext_zvkg,
    ext_zvkned,
    ext_zvknha,
    ext_zvknhb,
    ext_zvksed,
    ext_zvksh,
    ext_zvkt,
    ima_c,
    ima_fd,
    ima_v
}

choice ZigOsChoice_linux_RISCV_HWPROBE_KEY {
    base_behavior,
    cpuperf_0,
    highest_virt_address,
    ima_ext_0,
    ima_ext_1,
    marchid,
    mimpid,
    misaligned_scalar_perf,
    misaligned_vector_perf,
    mvendorid,
    time_csr_freq,
    vendor_ext_mips_0,
    vendor_ext_sifive_0,
    vendor_ext_thead_0,
    zicbom_block_size,
    zicbop_block_size,
    zicboz_block_size
}

choice ZigOsChoice_linux_RISCV_HWPROBE_MISALIGNED_SCALAR {
    emulated,
    fast,
    slow,
    unknown,
    unsupported
}

choice ZigOsChoice_linux_RISCV_HWPROBE_MISALIGNED_VECTOR {
    fast,
    slow,
    unknown,
    unsupported
}

choice ZigOsChoice_linux_RISCV_HWPROBE_SIFIVE_VENDOR_EXT {
    xsfvfnrclipxfqf,
    xsfvfwmaccqqq,
    xsfvqmaccdod,
    xsfvqmaccqoq
}

choice ZigOsChoice_linux_RLIM {
    infinity,
    saved_cur,
    saved_max
}

choice ZigOsChoice_linux_RWF {
    append,
    dsync,
    hipri,
    nowait,
    sync
}

choice ZigOsChoice_linux_SA {
    nocldstop,
    nocldwait,
    nodefer,
    onstack,
    resethand,
    restart,
    siginfo
}

choice ZigOsChoice_linux_SCHED {
    mode
}

choice ZigOsChoice_linux_SCM {
    credentials,
    pidfd,
    rights,
    security,
    timestamping_opt_stats,
    timestamping_pktinfo,
    txtime,
    wifi_status
}

choice ZigOsChoice_linux_SER {
    iso7816,
    rs485
}

choice ZigOsChoice_linux_SER_RS485 {
    addrb,
    addr_dest,
    addr_recv,
    enabled,
    rts_after_send,
    rts_on_send,
    rx_during_tx,
    terminate_bus
}

choice ZigOsChoice_linux_SFD {
    cloexec,
    nonblock
}

choice ZigOsChoice_linux_SHADOW_STACK {
    set_token
}

choice ZigOsChoice_linux_SO {
    acceptconn,
    attach_bpf,
    attach_filter,
    attach_reuseport_cbpf,
    attach_reuseport_ebpf,
    bindtodevice,
    bindtoifindex,
    bpf_extensions,
    broadcast,
    bsdcompat,
    busy_poll,
    cnx_advice,
    cookie,
    debug,
    detach_bpf,
    detach_filter,
    detach_reuseport_bpf,
    domain,
    dontroute,
    error,
    get_filter,
    incoming_cpu,
    incoming_napi_id,
    keepalive,
    linger,
    lock_filter,
    mark,
    max_pacing_rate,
    meminfo,
    nofcs,
    no_check,
    oobinline,
    passcred,
    passsec,
    peek_off,
    peercred,
    peergroups,
    peername,
    peersec,
    priority,
    protocol,
    rcvbuf,
    rcvbufforce,
    rcvlowat,
    rcvtimeo,
    rcvtimeo_new,
    reuseaddr,
    reuseport,
    rxq_ovfl,
    security_authentication,
    security_encryption_network,
    security_encryption_transport,
    select_err_queue,
    sndbuf,
    sndbufforce,
    sndlowat,
    sndtimeo,
    sndtimeo_new,
    timestamping_new,
    timestamping_old,
    timestampns_new,
    timestampns_old,
    timestamp_new,
    timestamp_old,
    txtime,
    type,
    wifi_status,
    zerocopy
}

choice ZigOsChoice_linux_SOL {
    aal,
    alg,
    atm,
    bluetooth,
    caif,
    dccp,
    decnet,
    icmpv6,
    ip,
    ipv6,
    irda,
    iucv,
    kcm,
    llc,
    netbeui,
    netlink,
    nfc,
    packet,
    pnpipe,
    pppol2tp,
    raw,
    rds,
    rxrpc,
    socket,
    tipc,
    tls,
    x25,
    xdp
}

choice ZigOsChoice_linux_SS {
    autodisarm,
    disable,
    onstack
}

choice ZigOsChoice_linux_STATX {
    basic_stats
}

choice ZigOsChoice_linux_T {
    cflsh,
    cgeta,
    cgets,
    cgets2,
    csbrk,
    csbrkp,
    cseta,
    csetaf,
    csetaw,
    csets,
    csets2,
    csetsf,
    csetsf2,
    csetsw,
    csetsw2,
    cxonc,
    fioasync,
    fioclex,
    fionbio,
    fionclex,
    fionread,
    fioqsize,
    ioccbrk,
    ioccons,
    iocexcl,
    iocgdev,
    iocgetd,
    iocgetp,
    iocgexcl,
    iocgicount,
    iocgiso7816,
    iocglcktrmios,
    iocgltc,
    iocgpgrp,
    iocgpkt,
    iocgptlck,
    iocgptn,
    iocgptpeer,
    iocgrs485,
    iocgserial,
    iocgsid,
    iocgsoftcar,
    iocgwinsz,
    iocinq,
    ioclinux,
    iocmbic,
    iocmbis,
    iocmget,
    iocmiwait,
    iocmset,
    iocnotty,
    iocnxcl,
    iocoutq,
    iocpkt,
    iocpkt_data,
    iocpkt_dostop,
    iocpkt_flushread,
    iocpkt_flushwrite,
    iocpkt_ioctl,
    iocpkt_nostop,
    iocpkt_start,
    iocpkt_stop,
    iocsbrk,
    iocsctty,
    iocserconfig,
    iocsergetlsr,
    iocsergetmulti,
    iocsergstruct,
    iocsergwild,
    iocsersetmulti,
    iocserswild,
    iocsetd,
    iocsetn,
    iocsetp,
    iocsig,
    iocsiso7816,
    iocslcktrmios,
    iocsltc,
    iocspgrp,
    iocsptlck,
    iocsrs485,
    iocsserial,
    iocssoftcar,
    iocsti,
    iocswinsz,
    iocvhangup
}

choice ZigOsChoice_linux_TABDLY {
    xtabs
}

choice ZigOsChoice_linux_TCP {
    cc_info,
    cm_inq,
    congestion,
    cork,
    defer_accept,
    fastopen,
    fastopen_connect,
    fastopen_key,
    fastopen_no_cookie,
    info,
    inq,
    keepcnt,
    keepidle,
    keepintvl,
    linger2,
    maxseg,
    md5sig,
    md5sig_ext,
    nodelay,
    notsent_lowat,
    queue_seq,
    quickack,
    repair,
    repair_off,
    repair_off_no_wp,
    repair_on,
    repair_options,
    repair_queue,
    repair_window,
    saved_syn,
    save_syn,
    syncnt,
    thin_dupack,
    thin_linear_timeouts,
    timestamp,
    tx_delay,
    ulp,
    user_timeout,
    window_clamp,
    zerocopy_receive
}

choice ZigOsChoice_linux_TFD {
    timer
}

choice ZigOsChoice_linux_UDP {
    cork,
    encap,
    gro,
    no_check6_rx,
    no_check6_tx,
    segment
}

choice ZigOsChoice_linux_UDP_ENCAP {
    espinudp,
    espinudp_non_ike,
    gtp0,
    gtp1u,
    l2tpinudp,
    rxrpc
}

choice ZigOsChoice_linux_UTIME {
    now,
    omit
}

choice ZigOsChoice_linux_XDP {
    copy,
    mmap_offsets,
    options,
    options_zerocopy,
    pgoff_rx_ring,
    pgoff_tx_ring,
    rx_ring,
    shared_umem,
    statistics,
    tx_ring,
    umem_completion_ring,
    umem_fill_ring,
    umem_pgoff_completion_ring,
    umem_pgoff_fill_ring,
    umem_reg,
    umem_unaligned_chunk_flag,
    use_need_wakeup,
    zerocopy
}

choice ZigOsChoice_linux_fanotify {
    event_info_type,
    initflags,
    markflags,
    markmask,
    event_info_fid,
    event_info_header,
    event_metadata,
    response
}

choice ZigOsChoice_linux_fanotify_event_metadata {
    version
}

choice ZigOsChoice_linux_io_uring_buf_reg {
    flags
}

choice ZigOsChoice_linux_rtattr {
    alignto
}

choice ZigOsChoice_linux_seccomp_ADDFD_FLAG {
    send,
    setfd
}

choice ZigOsChoice_linux_seccomp_FILTER_FLAG {
    log,
    new_listener,
    spec_allow,
    tsync,
    tsync_esrch
}

choice ZigOsChoice_linux_seccomp_IOCTL_NOTIF {
    addfd,
    id_valid,
    recv,
    send
}

choice ZigOsChoice_linux_seccomp_MODE {
    disabled,
    filter,
    strict
}

choice ZigOsChoice_linux_seccomp_RET {
    action,
    action_full,
    allow,
    data,
    errno,
    kill,
    kill_process,
    kill_thread,
    log,
    trace,
    trap,
    user_notif
}

choice ZigOsChoice_linux_speed_t {
    exta,
    extb
}

choice ZigOsChoice_plan9_ExecData {
    edata,
    end,
    etext
}

choice ZigOsChoice_uefi_EventType {
    signal_exit_boot_services,
    signal_virtual_address_change
}

choice ZigOsChoice_uefi_hii_PackageHeader {
    animations,
    device_path,
    end,
    fonts,
    forms,
    images,
    keyboard_layout,
    simple_fonsts,
    strings,
    type_all,
    type_guid,
    type_system_begin,
    type_system_end
}

choice ZigOsChoice_uefi_protocol_edid_Active {
    guid
}

choice ZigOsChoice_uefi_protocol_edid_Discovered {
    guid
}

choice ZigOsChoice_windows_ACCESS_MASK {
    generic,
    specific,
    standard
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific {
    directory,
    enlistment,
    event,
    file,
    iocompletion,
    jobobject,
    key,
    memorypartition,
    mutant,
    objecttype,
    process,
    rights_all,
    resourcemanager,
    section,
    semaphore,
    session,
    symboliclink,
    thread,
    timer,
    token,
    transaction,
    transactionmanager
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Directory {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Enlistment {
    all_access,
    generic_execute,
    generic_read,
    generic_write
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Event {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_File {
    all_access,
    directory,
    generic_execute,
    generic_read,
    generic_write,
    pipe
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_IoCompletion {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_JobObject {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Key {
    all_access,
    execute,
    read,
    wow64_res,
    write
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_MemoryPartition {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Mutant {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_ObjectType {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Process {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_ResourceManager {
    all_access,
    generic_execute,
    generic_read,
    generic_write
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Section {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Semaphore {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Session {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_SymbolicLink {
    all_access,
    all_access_ex
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Thread {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Timer {
    all_access
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Token {
    all_access,
    all_access_p,
    execute,
    read,
    trust_allowed_mask,
    trust_constraint_mask,
    write
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_Transaction {
    all_access,
    generic_execute,
    generic_read,
    generic_write,
    resource_manager_rights
}

choice ZigOsChoice_windows_ACCESS_MASK_Specific_TransactionManager {
    all_access,
    generic_execute,
    generic_read,
    generic_write
}

choice ZigOsChoice_windows_ACCESS_MASK_Standard {
    rights_all,
    rights
}

choice ZigOsChoice_windows_ACCESS_MASK_Standard_Rights {
    all,
    execute,
    read,
    required,
    write
}

choice ZigOsChoice_windows_AFD_BIND_INFO {
    mode
}

choice ZigOsChoice_windows_AFD_INFORMATION {
    type
}

choice ZigOsChoice_windows_AFD_OPEN_PACKET {
    full_ea_information,
    name
}

choice ZigOsChoice_windows_AFD_PARTIAL_DISCONNECT_INFO {
    mode
}

choice ZigOsChoice_windows_AFD_SOCKOPT_INFO {
    mode,
    unix_path
}

choice ZigOsChoice_windows_AFD_TRANSMIT_FILE_INFO {
    flags
}

choice ZigOsChoice_windows_CONSOLE {
    user_io
}

choice ZigOsChoice_windows_CONSOLE_USER_IO_INFO {
    cp,
    fill,
    read_output_character,
    screen_buffer,
    write
}

choice ZigOsChoice_windows_CONSOLE_USER_IO_INFO_CP {
    mode
}

choice ZigOsChoice_windows_CONSOLE_USER_IO_INFO_FILL {
    with
}

choice ZigOsChoice_windows_CONSOLE_USER_IO_INFO_FILL_WITH {
    tag
}

choice ZigOsChoice_windows_CONSOLE_USER_IO_INFO_READ_OUTPUT_CHARACTER {
    mode
}

choice ZigOsChoice_windows_CONSOLE_USER_IO_INFO_WRITE {
    mode
}

choice ZigOsChoice_windows_CTL_CODE {
    file_access,
    file_device,
    get_reparse_point,
    method,
    pipe,
    set_reparse_point
}

choice ZigOsChoice_windows_CTL_CODE_FILE_ACCESS {
    any_case,
    special
}

choice ZigOsChoice_windows_CTL_CODE_PIPE {
    assign_event,
    disconnect,
    flush,
    get_connection_attribute,
    get_handle_attribute,
    get_pipe_attribute,
    impersonate,
    internal_read,
    internal_read_ovflow,
    internal_transceive,
    internal_write,
    listen,
    peek,
    query_client_process,
    query_event,
    set_client_process,
    set_connection_attribute,
    set_handle_attribute,
    set_pipe_attribute,
    transceive,
    wait
}

choice ZigOsChoice_windows_DIRECTORY {
    notify_information_class
}

choice ZigOsChoice_windows_DIRECTORY_NOTIFY_INFORMATION_CLASS {
    maximum
}

choice ZigOsChoice_windows_DNS {
    addr,
    addr_max_sockaddr_length,
    custom_server,
    free_type,
    interface_settings,
    query,
    record_case,
    section,
    status,
    type
}

choice ZigOsChoice_windows_DNS_ADDR {
    array
}

choice ZigOsChoice_windows_DNS_CUSTOM_SERVER {
    flags,
    type
}

choice ZigOsChoice_windows_DNS_QUERY {
    cancel,
    completion_routine,
    request,
    result,
    standard
}

choice ZigOsChoice_windows_DNS_RECORD {
    flags
}

choice ZigOsChoice_windows_DNS_TYPE {
    any_case,
    nbstat
}

choice ZigOsChoice_windows_FILE {
    access_information,
    alignment_information,
    all_information,
    attribute,
    attribute_tag_info,
    basic_information,
    create_disposition,
    disposition,
    ea_information,
    end_of_file_information,
    fs_device_information,
    fs_volume_information,
    full_ea_information,
    information_class,
    internal_information,
    mode,
    name_flags,
    name_information,
    notify,
    pipe,
    position_information,
    rename_information,
    share,
    standard_information,
    use_file_pointer_position
}

choice ZigOsChoice_windows_FILE_CREATE_DISPOSITION {
    maximum_disposition
}

choice ZigOsChoice_windows_FILE_DISPOSITION {
    do_not_delete,
    information
}

choice ZigOsChoice_windows_FILE_DISPOSITION_INFORMATION {
    ex
}

choice ZigOsChoice_windows_FILE_INFORMATION_CLASS {
    maximum
}

choice ZigOsChoice_windows_FILE_MODE {
    information,
    valid_mailslot_option_flags,
    valid_option_flags,
    valid_pipe_option_flags,
    valid_set_option_flags
}

choice ZigOsChoice_windows_FILE_NOTIFY {
    change,
    extended_information,
    full_information,
    information
}

choice ZigOsChoice_windows_FILE_PIPE {
    completion_mode,
    configuration,
    end,
    information,
    local_information,
    read_mode,
    remote_information,
    state,
    type,
    wait_for_buffer
}

choice ZigOsChoice_windows_FILE_PIPE_TYPE {
    valid_mask
}

choice ZigOsChoice_windows_FILE_SHARE {
    valid_flags
}

choice ZigOsChoice_windows_FS_INFORMATION_CLASS {
    maximum
}

choice ZigOsChoice_windows_HEAP {
    flags,
    rtl_parameters
}

choice ZigOsChoice_windows_HEAP_FLAGS {
    allocation,
    class,
    create
}

choice ZigOsChoice_windows_HEAP_FLAGS_CLASS {
    mask
}

choice ZigOsChoice_windows_HEAP_FLAGS_CREATE {
    valid_mask
}

choice ZigOsChoice_windows_HEAP_RTL_PARAMETERS {
    commit_routine,
    segment
}

choice ZigOsChoice_windows_HEAP_RTL_PARAMETERS_SEGMENT {
    flg,
    memory_source,
    version
}

choice ZigOsChoice_windows_HEAP_RTL_PARAMETERS_SEGMENT_FLG {
    valid_flags
}

choice ZigOsChoice_windows_HEAP_RTL_PARAMETERS_SEGMENT_MEMORY_SOURCE {
    type,
    va_callbacks
}

choice ZigOsChoice_windows_HEAP_RTL_PARAMETERS_SEGMENT_MEMORY_SOURCE_TYPE {
    max
}

choice ZigOsChoice_windows_HEAP_RTL_PARAMETERS_SEGMENT_MEMORY_SOURCE_VA_CALLBACKS {
    allocate_virtual_memory_ex_callback,
    free_virtual_memory_ex_callback,
    memory_info_class,
    query_virtual_memory_callback
}

choice ZigOsChoice_windows_IOCTL {
    afd,
    condrv,
    ksec,
    mountmgr
}

choice ZigOsChoice_windows_IOCTL_AFD {
    accept,
    bind,
    connect,
    defer_accept,
    enum_network_events,
    event_select,
    get_address,
    get_connect_data,
    get_connect_options,
    get_context,
    get_context_length,
    get_disconnect_data,
    get_disconnect_options,
    get_information,
    get_qos,
    get_unaccepted_connect_data,
    no_operation,
    partial_disconnect,
    poll,
    query_handles,
    query_receive_info,
    queue_apc,
    receive,
    receive_datagram,
    recv_msg,
    rio,
    send,
    send_datagram,
    set_connect_data,
    set_connect_options,
    set_context,
    set_disconnect_data,
    set_disconnect_options,
    set_information,
    set_qos,
    size_connect_data,
    size_connect_options,
    size_disconnect_data,
    size_disconnect_options,
    sockopt,
    start_listen,
    super_accept,
    super_connect,
    transmit_file,
    validate_group,
    wait_for_listen,
    wait_for_listen_lifo
}

choice ZigOsChoice_windows_IOCTL_CONDRV {
    allow_via_uiaccess,
    complete_io,
    disconnect_pipe,
    get_display_size,
    get_font_size,
    get_server_pid,
    issue_user_io,
    launch_server,
    read_input,
    read_io,
    set_cursor,
    set_server_information,
    update_display,
    write_output
}

choice ZigOsChoice_windows_IOCTL_KSEC {
    gen_random
}

choice ZigOsChoice_windows_IOCTL_MOUNTMGR {
    query_dos_volume_path,
    query_points
}

choice ZigOsChoice_windows_KEY {
    value
}

choice ZigOsChoice_windows_KEY_VALUE {
    information_class,
    partial_information
}

choice ZigOsChoice_windows_KEY_VALUE_INFORMATION_CLASS {
    max
}

choice ZigOsChoice_windows_LDR {
    data_table_entry,
    dll_notification,
    get_dll_handle_ex,
    get_procedure_address,
    load
}

choice ZigOsChoice_windows_LDR_DLL_NOTIFICATION {
    cookie,
    data,
    reason,
    register
}

choice ZigOsChoice_windows_LDR_DLL_NOTIFICATION_DATA {
    loaded,
    unloaded
}

choice ZigOsChoice_windows_MEM {
    allocate,
    extended_parameter,
    free,
    map,
    unmap
}

choice ZigOsChoice_windows_MEM_EXTENDED_PARAMETER {
    type
}

choice ZigOsChoice_windows_MEM_EXTENDED_PARAMETER_TYPE {
    max
}

choice ZigOsChoice_windows_NET {
    ifindex,
    luid
}

choice ZigOsChoice_windows_OBJECT {
    attributes,
    basic_information,
    handle_flag,
    information_class,
    name_information
}

choice ZigOsChoice_windows_OBJECT_ATTRIBUTES {
    flags
}

choice ZigOsChoice_windows_OBJECT_ATTRIBUTES_Flags {
    valid_attributes
}

choice ZigOsChoice_windows_OBJECT_INFORMATION_CLASS {
    max
}

choice ZigOsChoice_windows_PROCESS {
    basic_information,
    infoclass,
    information,
    vm_counters
}

choice ZigOsChoice_windows_PROCESS_INFOCLASS {
    max
}

choice ZigOsChoice_windows_PS {
    attribute
}

choice ZigOsChoice_windows_PS_ATTRIBUTE {
    list,
    num,
    type
}

choice ZigOsChoice_windows_REG {
    loadoptions,
    openoptions,
    valuetype
}

choice ZigOsChoice_windows_REG_ValueType {
    dword_little_endian,
    qword_little_endian
}

choice ZigOsChoice_windows_SEC {
    image_no_execute
}

choice ZigOsChoice_windows_SYSTEM {
    basic_information,
    information_class
}

choice ZigOsChoice_windows_TDI {
    address,
    connection,
    receive,
    request,
    send,
    status
}

choice ZigOsChoice_windows_TDI_ADDRESS {
    ip,
    ip6,
    type
}

choice ZigOsChoice_windows_TDI_CONNECTION {
    context,
    information
}

choice ZigOsChoice_windows_TDI_REQUEST {
    accept,
    associate,
    connect,
    disconnect,
    listen,
    receive,
    send,
    send_datagram,
    status
}

choice ZigOsChoice_windows_THREAD {
    basic_information,
    create_flags,
    infoclass,
    stacksize
}

choice ZigOsChoice_windows_THREAD_CREATE_FLAGS {
    none_case
}

choice ZigOsChoice_windows_THREAD_INFOCLASS {
    max
}

choice ZigOsChoice_windows_VIRTUAL_MEMORY {
    information_class,
    memory_prefetch_information
}

choice ZigOsChoice_windows_VIRTUAL_MEMORY_INFORMATION_CLASS {
    max
}

choice ZigOsChoice_windows_VIRTUAL_MEMORY_MEMORY_PREFETCH_INFORMATION {
    vm_prefetch
}

choice ZigOsChoice_windows_crypt32_CERT_CHAIN {
    context,
    para,
    policy,
    usage_match
}

choice ZigOsChoice_windows_crypt32_CERT_CHAIN_USAGE_MATCH {
    type
}

choice ZigOsChoice_windows_crypt32_CERT_STORE {
    add,
    flag,
    prov
}

choice ZigOsChoice_windows_crypt32_ENCODING {
    type
}

choice ZigOsChoice_windows_crypt32_HTTPSPolicyCallbackData {
    authtype
}

choice ZigOsChoice_windows_ws2_32_IPPROTO {
    ggp,
    icmp,
    idp,
    igmp,
    ip,
    max,
    nd,
    pup,
    raw,
    rm,
    tcp,
    udp
}

choice ZigOsChoice_windows_ws2_32_SO {
    acceptconn,
    broadcast,
    bsp_state,
    compartment_id,
    conditional_accept,
    conndata,
    conndatalen,
    connect_time,
    connopt,
    connoptlen,
    debug,
    discdata,
    discdatalen,
    discopt,
    discoptlen,
    dontroute,
    error,
    group_id,
    group_priority,
    keepalive,
    linger,
    maxdg,
    maxpathdg,
    max_msg_size,
    oobinline,
    opentype,
    original_dst,
    pause_accept,
    port_scalability,
    protocol_infoa,
    protocol_infow,
    randomize_port,
    rcvbuf,
    rcvlowat,
    rcvtimeo,
    reuseaddr,
    reuse_multicastport,
    reuse_unicastport,
    sndbuf,
    sndlowat,
    sndtimeo,
    synchronous_alert,
    synchronous_nonalert,
    type,
    unix_path,
    update_accept_context,
    update_connect_context,
    useloopback
}

choice ZigOsChoice_windows_ws2_32_SOL {
    irlmp,
    socket
}

choice ZigOsChoice_windows_ws2_32_TCP {
    atmark,
    bsdurgent,
    congestion_algorithm,
    delay_fin_ack,
    expedited_1122,
    fail_connect_on_icmp_error,
    fastopen,
    icmp_error_info,
    keepalive,
    keepcnt,
    keepintvl,
    maxrt,
    maxrtms,
    maxseg,
    nodelay,
    nosynretries,
    nourg,
    offload_not_preferred,
    offload_no_preference,
    offload_preference,
    offload_preferred,
    stdurg,
    timestamps
}

alias ZigOsAlias_emscripten_siginfo_t = integer

alias ZigOsAlias_emscripten_stack_t = integer

alias ZigOsAlias_emscripten_struct_em_settled_result_t = integer

alias ZigOsAlias_linux_FUTEX2_FLAGS = integer

alias ZigOsAlias_linux_FUTEX2_SIZE = integer

alias ZigOsAlias_linux_PERF_RECORD_CPU_MODE = integer

alias ZigOsAlias_linux_SCHED_Mode = integer

alias ZigOsAlias_linux_TIMER = integer

alias ZigOsAlias_linux_bpf_Insn_Size = integer

alias ZigOsAlias_linux_bpf_kern_SockAddr = integer

alias ZigOsAlias_linux_cap_t = integer

alias ZigOsAlias_linux_cap_user_data_t = integer

alias ZigOsAlias_linux_cap_user_header_t = integer

alias ZigOsAlias_linux_clockid_t = integer

alias ZigOsAlias_linux_file_handle = integer

alias ZigOsAlias_linux_io_uring_buf_reg_Flags = integer

alias ZigOsAlias_linux_siginfo_t = integer

alias ZigOsAlias_linux_stack_t = integer

alias ZigOsAlias_linux_tc_cflag_t = integer

alias ZigOsAlias_linux_tc_iflag_t = integer

alias ZigOsAlias_linux_tc_lflag_t = integer

alias ZigOsAlias_linux_tc_oflag_t = integer

alias ZigOsAlias_linux_timerfd_clockid_t = integer

alias ZigOsAlias_uefi_Handle = integer

alias ZigOsAlias_uefi_Time = integer

alias ZigOsAlias_uefi_hii_Handle = integer

alias ZigOsAlias_wasi_advice_t = integer

alias ZigOsAlias_wasi_clockid_t = integer

alias ZigOsAlias_wasi_dirent_t = integer

alias ZigOsAlias_wasi_errno_t = integer

alias ZigOsAlias_wasi_event_t = integer

alias ZigOsAlias_wasi_eventfdreadwrite_t = integer

alias ZigOsAlias_wasi_eventtype_t = integer

alias ZigOsAlias_wasi_fdflags_t = integer

alias ZigOsAlias_wasi_fdstat_t = integer

alias ZigOsAlias_wasi_filestat_t = integer

alias ZigOsAlias_wasi_filetype_t = integer

alias ZigOsAlias_wasi_fstflags_t = integer

alias ZigOsAlias_wasi_lookupflags_t = integer

alias ZigOsAlias_wasi_oflags_t = integer

alias ZigOsAlias_wasi_preopentype_t = integer

alias ZigOsAlias_wasi_prestat_dir_t = integer

alias ZigOsAlias_wasi_prestat_t = integer

alias ZigOsAlias_wasi_prestat_u_t = integer

alias ZigOsAlias_wasi_rights_t = integer

alias ZigOsAlias_wasi_sdflags_t = integer

alias ZigOsAlias_wasi_signal_t = integer

alias ZigOsAlias_wasi_subscription_clock_t = integer

alias ZigOsAlias_wasi_subscription_fd_readwrite_t = integer

alias ZigOsAlias_wasi_subscription_t = integer

alias ZigOsAlias_wasi_subscription_u_t = integer

alias ZigOsAlias_wasi_subscription_u_u_t = integer

alias ZigOsAlias_wasi_whence_t = integer

alias ZigOsAlias_windows_AFD_BIND_INFO_MODE = integer

alias ZigOsAlias_windows_AFD_PARTIAL_DISCONNECT_INFO_MODE = integer

alias ZigOsAlias_windows_AFD_SOCKOPT_INFO_Mode = integer

alias ZigOsAlias_windows_AFD_TRANSMIT_FILE_INFO_FLAGS = integer

alias ZigOsAlias_windows_CLIENT_ID = integer

alias ZigOsAlias_windows_CONSOLE_USER_IO_INFO_CP_MODE = integer

alias ZigOsAlias_windows_CONSOLE_USER_IO_INFO_READ_OUTPUT_CHARACTER_MODE = integer

alias ZigOsAlias_windows_CONSOLE_USER_IO_INFO_WRITE_MODE = integer

alias ZigOsAlias_windows_DNS_CUSTOM_SERVER_FLAGS = integer

alias ZigOsAlias_windows_DNS_RECORD_FLAGS = integer

alias ZigOsAlias_windows_FILE_NAME_FLAGS = integer

alias ZigOsAlias_windows_FILE_PIPE_COMPLETION_MODE = integer

alias ZigOsAlias_windows_FILE_PIPE_READ_MODE = integer

alias ZigOsAlias_windows_FILE_RENAME_INFORMATION_FLAGS = integer

alias ZigOsAlias_windows_HINSTANCE = integer

alias ZigOsAlias_windows_HWND = integer

alias ZigOsAlias_windows_KSYSTEM_TIME = integer

record ZigOsStat {
    dev: integer,
    ino: integer,
    nlink: integer,
    mode: integer,
    uid: integer,
    gid: integer,
    rdev: integer,
    size: integer,
    blksize: integer,
    blocks: integer,
    atime: integer,
    mtime: integer,
    ctime: integer,
}

record ZigOsTermios {
    iflag: integer,
    oflag: integer,
    cflag: integer,
    lflag: integer,
    line: integer,
    cc: [integer],
}

record ZigOsDirent {
    ino: integer,
    off: integer,
    reclen: integer,
    type: integer,
    name: string,
}

record ZigOsSigaction {
    handler: integer,
    flags: integer,
    restorer: integer,
    mask: integer,
}

record ZigOsTimespec {
    sec: integer,
    nsec: integer,
}

record ZigOsRlimit {
    cur: integer,
    max: integer,
}

record ZigOsIovec {
    base: integer,
    len: integer,
}

record ZigOsRusage {
    utime_sec: integer,
    utime_usec: integer,
    stime_sec: integer,
    stime_usec: integer,
    maxrss: integer,
    ixrss: integer,
    idrss: integer,
    isrss: integer,
    minflt: integer,
    majflt: integer,
    nswap: integer,
    inblock: integer,
    oublock: integer,
    msgsnd: integer,
    msgrcv: integer,
    nsignals: integer,
    nvcsw: integer,
    nivcsw: integer,
}

record ZigOsPollFd {
    fd: integer,
    events: integer,
    revents: integer,
}

record ZigOsUtsName {
    sysname: string,
    nodename: string,
    release: string,
    version: string,
    machine: string,
}

record ZigOsWinsize {
    ws_row: integer,
    ws_col: integer,
    ws_xpixel: integer,
    ws_ypixel: integer,
}

record ZigOsFlock {
    type: integer,
    whence: integer,
    start: integer,
    len: integer,
    pid: integer,
}

record ZigOsAddrinfo {
    flags: integer,
    family: integer,
    socktype: integer,
    protocol: integer,
    addrlen: integer,
    canonname: integer,
    addr: integer,
    next: integer,
}

record ZigOsSockaddr {
    family: integer,
    data: [integer],
}

record ZigOsSockaddrIn {
    family: integer,
    port: integer,
    address: integer,
    zero: [integer],
}

record ZigOsSockaddrIn6 {
    family: integer,
    port: integer,
    flowinfo: integer,
    address: [integer],
    scope_id: integer,
}

record ZigOsSockaddrUn {
    family: integer,
    path: string,
}

record ZigOsSockaddrStorage {
    family: integer,
    data: [integer],
}

record ZigOsKevent {
    ident: integer,
    filter: integer,
    flags: integer,
    fflags: integer,
    data: integer,
    udata: integer,
}

record ZigOsWinSecurityAttributes {
    length: integer,
    security_descriptor: integer,
    inherit_handle: boolean,
}

record ZigOsWinCriticalSection {
    debug_info: integer,
    lock_count: integer,
    recursion_count: integer,
    owning_thread: integer,
    locked: integer,
}

record ZigOsWinLargeInteger {
    low: integer,
    high: integer,
}

record ZigOsWinHostent {
    name: string,
    aliases: integer,
    addr_type: integer,
    length: integer,
    addr_list: integer,
}

record ZigOsWinLinger {
    onoff: integer,
    linger: integer,
}

record ZigOsWinTimeval {
    tv_sec: integer,
    tv_usec: integer,
}

alias ZigOsAlias_HANDLE = integer
alias ZigOsAlias_HMODULE = integer
alias ZigOsAlias_fd = integer
alias ZigOsAlias_socklen = integer

choice ZigErrno {
    success,
    perm,
    noent,
    srch,
    intr,
    io,
    nxio,
    two,
    again,
    nomem,
    acce,
    fault,
    busy,
    exist,
    xdev,
    nodev,
    notdir,
    isdir,
    inval,
    nfile,
    mfile,
    notty,
    fbig,
    nospc,
    spipe,
    rofs,
    mlink,
    pipe,
    dom,
    range,
    deadlk,
    nametoolong,
    nolck,
    nosys,
    notempty,
    loop,
    overflow,
    wouldblock,
    connreset,
    connaborted,
    connrefused,
    timedout,
}

choice ZigSignal {
    hup, int, quit, ill, trap, abrt, bus, fpe, kill, usr1, segv, usr2,
    pipe, alrm, term, stkflt, chld, cont, stop, tstp, ttin, ttout, urg,
    xcpu, xfsz, vtalrm, prof, winch, io, pwr, sys,
}

choice ZigLockType {
    sh,
    ex,
    nb,
    un,
}

choice ZigLogLevel {
    emerg,
    alert,
    crit,
    err,
    warning,
    notice,
    info,
    debug,
}

choice ZigOpenFlags {
    rdonly,
    wronly,
    rdwr,
    accmode,
    creat,
    excl,
    noctty,
    trunc,
    append,
    nonblock,
    dsync,
    sync,
    direct,
    directory,
    cloexec,
    path,
    tmpfile,
}

choice ZigFcntlCmd {
    dupfd,
    getfd,
    setfd,
    getfl,
    setfl,
    getlk,
    setlk,
    setlkw,
    dupfd_cloexec,
    getown,
    setown,
    getlease,
    setlease,
}

choice ZigSeek {
    set,
    cur,
    end,
    data,
    hole,
}

choice ZigProt {
    none,
    read,
    write,
    exec,
    growdown,
    growsup,
}

choice ZigMapFlags {
    shared,
    private,
    fixed,
    anonymous,
    noreserve,
    growdown,
    lock,
    populate,
    nonblock,
    stack,
    huge,
    sync,
    fixed_noreplace,
}

choice ZigAddrFamily {
    unspec,
    unix,
    local,
    inet,
    inet6,
    netlink,
    packet,
    can,
    bluetooth,
    alg,
    bridge,
    ipx,
    ax25,
    appletalk,
    vsock,
}

choice ZigSockType {
    stream,
    dgram,
    raw,
    rdm,
    seqpacket,
    dccp,
    packet,
    nonblock,
    cloexec,
}

choice ZigMsgFlags {
    oob,
    peek,
    dontroute,
    ctrunc,
    dontwait,
    eor,
    waitall,
    nosignal,
    more,
    confirm,
    errqueue,
}

choice ZigShutdownHow {
    rd,
    wr,
    rdwr,
}

choice ZigClockId {
    realtime,
    monotonic,
    process_cputime_id,
    thread_cputime_id,
    boottime,
    realtime_alarm,
    boottime_alarm,
    tai,
}

choice ZigAtFlags {
    fdcwd,
    symlink_nofollow,
    symlink_follow,
    remove_dir,
    empty_path,
    no_automount,
    statx_sync_as_stat,
    statx_force_sync,
    statx_dont_sync,
}

choice ZigPollFlags {
    in,
    pri,
    out,
    err,
    hup,
    nval,
    rdnorm,
    rdband,
    wrnorm,
    wrband,
}

choice ZigDirentType {
    unknown,
    fifo,
    chr,
    dir,
    blk,
    reg,
    lnk,
    sock,
    wthr,
}

constant ZIGOSTYPES_EMSCRIPTEN_UTIME_NOW = 0
constant ZIGOSTYPES_EMSCRIPTEN_UTIME_OMIT = 0
constant ZIGOSTYPES_EMSCRIPTEN_BLKCNT_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_BLKSIZE_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_CLOCK_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_CPU_COUNT_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_CPU_SET_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_DEV_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_EM_PROMISE_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_ENUM_EM_PROMISE_RESULT_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_GID_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_INO_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_MODE_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_MSGHDR = 0
constant ZIGOSTYPES_EMSCRIPTEN_MSGHDR_CONST = 0
constant ZIGOSTYPES_EMSCRIPTEN_NFDS_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_NLINK_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_OFF_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_PID_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_RLIM_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_SIGSET_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_TIME_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_UID_T = 0
constant ZIGOSTYPES_EMSCRIPTEN_WORKER_HANDLE = 0
constant ZIGOSTYPES_LINUX__ = 2147483648
constant ZIGOSTYPES_LINUX___AES = 1
constant ZIGOSTYPES_LINUX___ARCH_2_07 = 2147483648
constant ZIGOSTYPES_LINUX___ARCH_3_00 = 8388608
constant ZIGOSTYPES_LINUX___ARCH_3_1 = 262144
constant ZIGOSTYPES_LINUX___ARCH_3_2 = 65536
constant ZIGOSTYPES_LINUX___CRC32 = 16
constant ZIGOSTYPES_LINUX___DARN = 2097152
constant ZIGOSTYPES_LINUX___DMF = 32768
constant ZIGOSTYPES_LINUX___DSCR = 536870912
constant ZIGOSTYPES_LINUX___EBB = 268435456
constant ZIGOSTYPES_LINUX___FSGSBASE = 2
constant ZIGOSTYPES_LINUX___HAS_IEEE128 = 4194304
constant ZIGOSTYPES_LINUX___HTM = 1073741824
constant ZIGOSTYPES_LINUX___HTM_NOSC = 16777216
constant ZIGOSTYPES_LINUX___HTM_NO_SUSPEND = 524288
constant ZIGOSTYPES_LINUX___ISEL = 134217728
constant ZIGOSTYPES_LINUX___MMA = 131072
constant ZIGOSTYPES_LINUX___PMULL = 2
constant ZIGOSTYPES_LINUX___RING3MWAIT = 1
constant ZIGOSTYPES_LINUX___SB = 32
constant ZIGOSTYPES_LINUX___SCV = 1048576
constant ZIGOSTYPES_LINUX___SHA1 = 4
constant ZIGOSTYPES_LINUX___SHA2 = 8
constant ZIGOSTYPES_LINUX___SSBS = 64
constant ZIGOSTYPES_LINUX___TAR = 67108864
constant ZIGOSTYPES_LINUX___VEC_CRYPTO = 33554432
constant ZIGOSTYPES_LINUX_AUDIT_ARCH_CURRENT = 0
constant ZIGOSTYPES_LINUX_CGETS2 = 0
constant ZIGOSTYPES_LINUX_CLD = 0
constant ZIGOSTYPES_LINUX_CSETS2 = 0
constant ZIGOSTYPES_LINUX_CSETSF2 = 0
constant ZIGOSTYPES_LINUX_CSETSW2 = 0
constant ZIGOSTYPES_LINUX_DFL = 0
constant ZIGOSTYPES_LINUX_ERR = 0
constant ZIGOSTYPES_LINUX_ETH_P__ = 4
constant ZIGOSTYPES_LINUX_ELF_SYMNDX = 0
constant ZIGOSTYPES_LINUX_FIOQSIZE = 0
constant ZIGOSTYPES_LINUX_HWCAP___AFP = 1048576
constant ZIGOSTYPES_LINUX_HWCAP___BF16 = 16384
constant ZIGOSTYPES_LINUX_HWCAP___BTI = 131072
constant ZIGOSTYPES_LINUX_HWCAP___CSSC = 17179869184
constant ZIGOSTYPES_LINUX_HWCAP___DCPODP = 1
constant ZIGOSTYPES_LINUX_HWCAP___DGH = 32768
constant ZIGOSTYPES_LINUX_HWCAP___EBF16 = 4294967296
constant ZIGOSTYPES_LINUX_HWCAP___ECV = 524288
constant ZIGOSTYPES_LINUX_HWCAP___F16F32DOT = 512
constant ZIGOSTYPES_LINUX_HWCAP___F16F32MM = 1024
constant ZIGOSTYPES_LINUX_HWCAP___F16MM = 256
constant ZIGOSTYPES_LINUX_HWCAP___F8CVT = 2251799813685248
constant ZIGOSTYPES_LINUX_HWCAP___F8DP2 = 18014398509481984
constant ZIGOSTYPES_LINUX_HWCAP___F8DP4 = 9007199254740992
constant ZIGOSTYPES_LINUX_HWCAP___F8E4M3 = 36028797018963968
constant ZIGOSTYPES_LINUX_HWCAP___F8E5M2 = 72057594037927936
constant ZIGOSTYPES_LINUX_HWCAP___F8FMA = 4503599627370496
constant ZIGOSTYPES_LINUX_HWCAP___FAMINMAX = 1125899906842624
constant ZIGOSTYPES_LINUX_HWCAP___FLAGM2 = 128
constant ZIGOSTYPES_LINUX_HWCAP___FPMR = 281474976710656
constant ZIGOSTYPES_LINUX_HWCAP___FRINT = 256
constant ZIGOSTYPES_LINUX_HWCAP___HBC = 17592186044416
constant ZIGOSTYPES_LINUX_HWCAP___I8MM = 8192
constant ZIGOSTYPES_LINUX_HWCAP___LRCPC3 = 70368744177664
constant ZIGOSTYPES_LINUX_HWCAP___LS64 = 8
constant ZIGOSTYPES_LINUX_HWCAP___LSE128 = 140737488355328
constant ZIGOSTYPES_LINUX_HWCAP___LSFE = 4
constant ZIGOSTYPES_LINUX_HWCAP___LUT = 562949953421312
constant ZIGOSTYPES_LINUX_HWCAP___MOPS = 8796093022208
constant ZIGOSTYPES_LINUX_HWCAP___MTE = 262144
constant ZIGOSTYPES_LINUX_HWCAP___MTE3 = 4194304
constant ZIGOSTYPES_LINUX_HWCAP___MTE_FAR = 1
constant ZIGOSTYPES_LINUX_HWCAP___MTE_STORE_ONLY = 2
constant ZIGOSTYPES_LINUX_HWCAP___POE = -9223372036854775807 - 1
constant ZIGOSTYPES_LINUX_HWCAP___RNG = 65536
constant ZIGOSTYPES_LINUX_HWCAP___RPRES = 2097152
constant ZIGOSTYPES_LINUX_HWCAP___RPRFM = 34359738368
constant ZIGOSTYPES_LINUX_HWCAP___SME = 8388608
constant ZIGOSTYPES_LINUX_HWCAP___SME2 = 137438953472
constant ZIGOSTYPES_LINUX_HWCAP___SME2P1 = 274877906944
constant ZIGOSTYPES_LINUX_HWCAP___SME2P3 = 128
constant ZIGOSTYPES_LINUX_HWCAP___SME_B16B16 = 2199023255552
constant ZIGOSTYPES_LINUX_HWCAP___SME_B16F32 = 268435456
constant ZIGOSTYPES_LINUX_HWCAP___SME_BI32I32 = 1099511627776
constant ZIGOSTYPES_LINUX_HWCAP___SME_F16F16 = 4398046511104
constant ZIGOSTYPES_LINUX_HWCAP___SME_F16F32 = 134217728
constant ZIGOSTYPES_LINUX_HWCAP___SME_F32F32 = 536870912
constant ZIGOSTYPES_LINUX_HWCAP___SME_F64F64 = 33554432
constant ZIGOSTYPES_LINUX_HWCAP___SME_F8F16 = 288230376151711744
constant ZIGOSTYPES_LINUX_HWCAP___SME_F8F32 = 576460752303423488
constant ZIGOSTYPES_LINUX_HWCAP___SME_FA64 = 1073741824
constant ZIGOSTYPES_LINUX_HWCAP___SME_I16I32 = 549755813888
constant ZIGOSTYPES_LINUX_HWCAP___SME_I16I64 = 16777216
constant ZIGOSTYPES_LINUX_HWCAP___SME_I8I32 = 67108864
constant ZIGOSTYPES_LINUX_HWCAP___SME_LUT6 = 64
constant ZIGOSTYPES_LINUX_HWCAP___SME_LUTV2 = 144115188075855872
constant ZIGOSTYPES_LINUX_HWCAP___SME_SF8DP2 = 4611686018427387904
constant ZIGOSTYPES_LINUX_HWCAP___SME_SF8DP4 = 2305843009213693952
constant ZIGOSTYPES_LINUX_HWCAP___SME_SF8FMA = 1152921504606846976
constant ZIGOSTYPES_LINUX_HWCAP___SVE2 = 2
constant ZIGOSTYPES_LINUX_HWCAP___SVE2P1 = 68719476736
constant ZIGOSTYPES_LINUX_HWCAP___SVE2P3 = 32
constant ZIGOSTYPES_LINUX_HWCAP___SVEAES = 4
constant ZIGOSTYPES_LINUX_HWCAP___SVEBF16 = 4096
constant ZIGOSTYPES_LINUX_HWCAP___SVEBITPERM = 16
constant ZIGOSTYPES_LINUX_HWCAP___SVEF32MM = 1024
constant ZIGOSTYPES_LINUX_HWCAP___SVEF64MM = 2048
constant ZIGOSTYPES_LINUX_HWCAP___SVEI8MM = 512
constant ZIGOSTYPES_LINUX_HWCAP___SVEPMULL = 8
constant ZIGOSTYPES_LINUX_HWCAP___SVESHA3 = 32
constant ZIGOSTYPES_LINUX_HWCAP___SVESM4 = 64
constant ZIGOSTYPES_LINUX_HWCAP___SVE_B16B16 = 35184372088832
constant ZIGOSTYPES_LINUX_HWCAP___SVE_B16MM = 16
constant ZIGOSTYPES_LINUX_HWCAP___SVE_EBF16 = 8589934592
constant ZIGOSTYPES_LINUX_HWCAP___SVE_LUT6 = 2048
constant ZIGOSTYPES_LINUX_HWCAP___WFXT = 2147483648
constant ZIGOSTYPES_LINUX_IFLA_TARGET_NETNSID = 0
constant ZIGOSTYPES_LINUX_IGN = 0
constant ZIGOSTYPES_LINUX_IOCGDEV = 0
constant ZIGOSTYPES_LINUX_IOCGETC = 0
constant ZIGOSTYPES_LINUX_IOCGETP = 0
constant ZIGOSTYPES_LINUX_IOCGEXCL = 0
constant ZIGOSTYPES_LINUX_IOCGISO7816 = 0
constant ZIGOSTYPES_LINUX_IOCGLTC = 0
constant ZIGOSTYPES_LINUX_IOCGPKT = 0
constant ZIGOSTYPES_LINUX_IOCGPTLCK = 0
constant ZIGOSTYPES_LINUX_IOCGPTN = 0
constant ZIGOSTYPES_LINUX_IOCGPTPEER = 0
constant ZIGOSTYPES_LINUX_IOCSETC = 0
constant ZIGOSTYPES_LINUX_IOCSETN = 0
constant ZIGOSTYPES_LINUX_IOCSETP = 0
constant ZIGOSTYPES_LINUX_IOCSIG = 0
constant ZIGOSTYPES_LINUX_IOCSISO7816 = 0
constant ZIGOSTYPES_LINUX_IOCSLTC = 0
constant ZIGOSTYPES_LINUX_IOCSPTLCK = 0
constant ZIGOSTYPES_LINUX_IOCSTART = 0
constant ZIGOSTYPES_LINUX_IOCSTOP = 0
constant ZIGOSTYPES_LINUX_IOT = 0
constant ZIGOSTYPES_LINUX_IPV6__ = 8
constant ZIGOSTYPES_LINUX_PR_SET_PTRACER_ANY = 0
constant ZIGOSTYPES_LINUX_PTRACE_O_TRACEVFORK = 0
constant ZIGOSTYPES_LINUX_PWR = 0
constant ZIGOSTYPES_LINUX_SECBIT_KEEP_CAPS = 0
constant ZIGOSTYPES_LINUX_SECBIT_KEEP_CAPS_LOCKED = 0
constant ZIGOSTYPES_LINUX_SECBIT_NOROOT = 0
constant ZIGOSTYPES_LINUX_SECBIT_NOROOT_LOCKED = 0
constant ZIGOSTYPES_LINUX_SECBIT_NO_CAP_AMBIENT_RAISE = 0
constant ZIGOSTYPES_LINUX_SECBIT_NO_CAP_AMBIENT_RAISE_LOCKED = 0
constant ZIGOSTYPES_LINUX_SECBIT_NO_SETUID_FIXUP = 0
constant ZIGOSTYPES_LINUX_SECBIT_NO_SETUID_FIXUP_LOCKED = 0
constant ZIGOSTYPES_LINUX_SECURE_ALL_BITS = 0
constant ZIGOSTYPES_LINUX_SECURE_ALL_LOCKS = 0
constant ZIGOSTYPES_LINUX_SIG_DFL = 0
constant ZIGOSTYPES_LINUX_SIG_ERR = 0
constant ZIGOSTYPES_LINUX_SIG_IGN = 0
constant ZIGOSTYPES_LINUX_SIG_IOT = 0
constant ZIGOSTYPES_LINUX_SIG_POLL = 0
constant ZIGOSTYPES_LINUX_SIGSTKSZ = 0
constant ZIGOSTYPES_LINUX_SIOCGSTAMP = 0
constant ZIGOSTYPES_LINUX_SIOCGSTAMPNS = 0
constant ZIGOSTYPES_LINUX_SIOCGSTAMPNS_NEW = 0
constant ZIGOSTYPES_LINUX_SIOCGSTAMPNS_OLD = 0
constant ZIGOSTYPES_LINUX_SIOCGSTAMP_NEW = 0
constant ZIGOSTYPES_LINUX_SIOCGSTAMP_OLD = 0
constant ZIGOSTYPES_LINUX_STATX_BASIC_STATS = 0
constant ZIGOSTYPES_LINUX_SYS = 0
constant ZIGOSTYPES_LINUX_UTIME_NOW = 0
constant ZIGOSTYPES_LINUX_UTIME_OMIT = 0
constant ZIGOSTYPES_LINUX_VFS_CAP_FLAGS_MASK = 0
constant ZIGOSTYPES_LINUX_XATTR_CAPS_SZ_1 = 0
constant ZIGOSTYPES_LINUX_XATTR_CAPS_SZ_2 = 0
constant ZIGOSTYPES_LINUX_BLKCNT_T = 0
constant ZIGOSTYPES_LINUX_BLKSIZE_T = 0
constant ZIGOSTYPES_LINUX_CC_T = 0
constant ZIGOSTYPES_LINUX_CLOCK_T = 0
constant ZIGOSTYPES_LINUX_CMSG_ALIGN = 0
constant ZIGOSTYPES_LINUX_CPU_COUNT_T = 0
constant ZIGOSTYPES_LINUX_CPU_SET_T = 0
constant ZIGOSTYPES_LINUX_DEV_T = 0
constant ZIGOSTYPES_LINUX_ELF_AUX_MAYBE = 0
constant ZIGOSTYPES_LINUX_FD_T = 0
constant ZIGOSTYPES_LINUX_FSID_T = 0
constant ZIGOSTYPES_LINUX_GID_T = 0
constant ZIGOSTYPES_LINUX_IN_PORT_T = 0
constant ZIGOSTYPES_LINUX_INO_T = 0
constant ZIGOSTYPES_LINUX_KERNEL_RWF = 0
constant ZIGOSTYPES_LINUX_KERNEL_TIMESPEC_NOW = 0
constant ZIGOSTYPES_LINUX_KERNEL_TIMESPEC_OMIT = 0
constant ZIGOSTYPES_LINUX_MODE_T = 0
constant ZIGOSTYPES_LINUX_NFDS_T = 0
constant ZIGOSTYPES_LINUX_NLINK_T = 0
constant ZIGOSTYPES_LINUX_OFF_T = 0
constant ZIGOSTYPES_LINUX_PID_T = 0
constant ZIGOSTYPES_LINUX_RESTORE = 0
constant ZIGOSTYPES_LINUX_RESTORE_RT = 0
constant ZIGOSTYPES_LINUX_RLIM_T = 0
constant ZIGOSTYPES_LINUX_SA_FAMILY_T = 0
constant ZIGOSTYPES_LINUX_SECCOMP_IOCTL_NOTIF_ADDFD = 0
constant ZIGOSTYPES_LINUX_SECCOMP_IOCTL_NOTIF_ID_VALID = 0
constant ZIGOSTYPES_LINUX_SECCOMP_IOCTL_NOTIF_RECV = 0
constant ZIGOSTYPES_LINUX_SECCOMP_IOCTL_NOTIF_SEND = 0
constant ZIGOSTYPES_LINUX_SIGSET_T = 0
constant ZIGOSTYPES_LINUX_SOCKETCALL = 0
constant ZIGOSTYPES_LINUX_SYSCALL0 = 0
constant ZIGOSTYPES_LINUX_SYSCALL1 = 0
constant ZIGOSTYPES_LINUX_SYSCALL2 = 0
constant ZIGOSTYPES_LINUX_SYSCALL3 = 0
constant ZIGOSTYPES_LINUX_SYSCALL4 = 0
constant ZIGOSTYPES_LINUX_SYSCALL5 = 0
constant ZIGOSTYPES_LINUX_SYSCALL6 = 0
constant ZIGOSTYPES_LINUX_SYSCALL7 = 0
constant ZIGOSTYPES_LINUX_SYSCALL_FORK = 0
constant ZIGOSTYPES_LINUX_SYSCALL_LSEEK = 0
constant ZIGOSTYPES_LINUX_SYSCALL_PIPE = 0
constant ZIGOSTYPES_LINUX_TCFLAG_T = 0
constant ZIGOSTYPES_LINUX_TLS_AREA_DESC = 0
constant ZIGOSTYPES_LINUX_UID_T = 0
constant ZIGOSTYPES_LINUX_USER_DESC = 0
constant ZIGOSTYPES_PLAN9_EXECDATA_EDATA = 0
constant ZIGOSTYPES_PLAN9_EXECDATA_END = 0
constant ZIGOSTYPES_PLAN9_EXECDATA_ETEXT = 0
constant ZIGOSTYPES_PLAN9_PLINK = 0
constant ZIGOSTYPES_PLAN9_FD_T = 0
constant ZIGOSTYPES_PLAN9_MODE_T = 0
constant ZIGOSTYPES_PLAN9_SIGINFO_T = 0
constant ZIGOSTYPES_PLAN9_SIGSET_T = 0
constant ZIGOSTYPES_PLAN9_TOS = 0
constant ZIGOSTYPES_UEFI_ERROR = 0
constant ZIGOSTYPES_UEFI_EVENTTYPE_SIGNAL_EXIT_BOOT_SERVICES = 0
constant ZIGOSTYPES_UEFI_EVENTTYPE_SIGNAL_VIRTUAL_ADDRESS_CHANGE = 0
constant ZIGOSTYPES_UEFI_PAGE = 0
constant ZIGOSTYPES_UEFI_TIME_UNSPECIFIED_TIMEZONE = 2047
constant ZIGOSTYPES_UEFI_UNEXPECTEDERROR = 0
constant ZIGOSTYPES_UEFI_EFI_POOL_MEMORY_TYPE = 0
constant ZIGOSTYPES_UEFI_HANDLE = 0
constant ZIGOSTYPES_UEFI_POOL_ALLOCATOR_RAW_POOL_ALLOCATOR = 0
constant ZIGOSTYPES_UEFI_PROTOCOL_IP6SERVICEBINDING = 0
constant ZIGOSTYPES_UEFI_PROTOCOL_UDP6SERVICEBINDING = 0
constant ZIGOSTYPES_UEFI_PROTOCOL_EDID_ACTIVE_GUID = 0
constant ZIGOSTYPES_UEFI_PROTOCOL_EDID_DISCOVERED_GUID = 0
constant ZIGOSTYPES_UEFI_PROTOCOL_EDID_OVERRIDE_GETEDIDERROR = 0
constant ZIGOSTYPES_UEFI_PROTOCOL_EDID_OVERRIDE_GUID = 0
constant ZIGOSTYPES_UEFI_SYSTEM_TABLE = 0
constant ZIGOSTYPES_UEFI_TABLES_MEMORYTYPE_OEM = 0
constant ZIGOSTYPES_UEFI_TABLES_MEMORYTYPE_VENDOR = 0
constant ZIGOSTYPES_UEFI_TABLES_PHYSICALADDRESS = 0
constant ZIGOSTYPES_UEFI_TABLES_GLOBAL_VARIABLE = 0
constant ZIGOSTYPES_WASI_DEVICE_T = 0
constant ZIGOSTYPES_WASI_DIRCOOKIE_T = 0
constant ZIGOSTYPES_WASI_DIRNAMLEN_T = 0
constant ZIGOSTYPES_WASI_EVENTRWFLAGS_T = 0
constant ZIGOSTYPES_WASI_EXITCODE_T = 0
constant ZIGOSTYPES_WASI_FD_T = 0
constant ZIGOSTYPES_WASI_FILEDELTA_T = 0
constant ZIGOSTYPES_WASI_FILESIZE_T = 0
constant ZIGOSTYPES_WASI_INODE_T = 0
constant ZIGOSTYPES_WASI_LINKCOUNT_T = 0
constant ZIGOSTYPES_WASI_RIFLAGS_T = 0
constant ZIGOSTYPES_WASI_ROFLAGS_T = 0
constant ZIGOSTYPES_WASI_SIFLAGS_T = 0
constant ZIGOSTYPES_WASI_SUBCLOCKFLAGS_T = 0
constant ZIGOSTYPES_WASI_TIMESTAMP_T = 0
constant ZIGOSTYPES_WASI_USERDATA_T = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_DIRECTORY_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_ENLISTMENT_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_ENLISTMENT_GENERIC_EXECUTE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_ENLISTMENT_GENERIC_READ = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_ENLISTMENT_GENERIC_WRITE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_EVENT_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_FILE_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_FILE_GENERIC_EXECUTE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_FILE_GENERIC_READ = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_FILE_GENERIC_WRITE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_IOCOMPLETION_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_JOBOBJECT_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_KEY_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_KEY_READ = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_KEY_WOW64_RES = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_KEY_WRITE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_MEMORYPARTITION_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_MUTANT_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_OBJECTTYPE_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_PROCESS_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_RIGHTS_ALL = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_RESOURCEMANAGER_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_RESOURCEMANAGER_GENERIC_EXECUTE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_RESOURCEMANAGER_GENERIC_READ = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_RESOURCEMANAGER_GENERIC_WRITE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_SECTION_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_SEMAPHORE_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_SESSION_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_SYMBOLICLINK_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_SYMBOLICLINK_ALL_ACCESS_EX = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_THREAD_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TIMER_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TOKEN_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TOKEN_ALL_ACCESS_P = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TOKEN_EXECUTE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TOKEN_READ = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TOKEN_TRUST_ALLOWED_MASK = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TOKEN_TRUST_CONSTRAINT_MASK = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TOKEN_WRITE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TRANSACTION_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TRANSACTION_GENERIC_EXECUTE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TRANSACTION_GENERIC_READ = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TRANSACTION_GENERIC_WRITE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TRANSACTION_RESOURCE_MANAGER_RIGHTS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TRANSACTIONMANAGER_ALL_ACCESS = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TRANSACTIONMANAGER_GENERIC_EXECUTE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TRANSACTIONMANAGER_GENERIC_READ = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_SPECIFIC_TRANSACTIONMANAGER_GENERIC_WRITE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_STANDARD_RIGHTS_ALL = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_STANDARD_RIGHTS_EXECUTE = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_STANDARD_RIGHTS_READ = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_STANDARD_RIGHTS_REQUIRED = 0
constant ZIGOSTYPES_WINDOWS_ACCESS_MASK_STANDARD_RIGHTS_WRITE = 0
constant ZIGOSTYPES_WINDOWS_AFD_OPEN_PACKET_NAME = 0
constant ZIGOSTYPES_WINDOWS_ANSI_STRING = 0
constant ZIGOSTYPES_WINDOWS_ATOM = 0
constant ZIGOSTYPES_WINDOWS_BOOL = 0
constant ZIGOSTYPES_WINDOWS_BOOLEAN = 0
constant ZIGOSTYPES_WINDOWS_BSTR = 0
constant ZIGOSTYPES_WINDOWS_BYTE = 0
constant ZIGOSTYPES_WINDOWS_CHAR = 0
constant ZIGOSTYPES_WINDOWS_CONDITION_VARIABLE_INIT = 0
constant ZIGOSTYPES_WINDOWS_CONSOLE_USER_IO_GET_MODE = 0
constant ZIGOSTYPES_WINDOWS_CONSOLE_USER_IO_GET_SCREEN_BUFFER_INFO = 0
constant ZIGOSTYPES_WINDOWS_CONSOLE_USER_IO_INFO_FILL_WITH_TAG = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_FILE_ACCESS_ANY = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_GET_REPARSE_POINT = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_ASSIGN_EVENT = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_DISCONNECT = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_FLUSH = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_GET_CONNECTION_ATTRIBUTE = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_GET_HANDLE_ATTRIBUTE = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_GET_PIPE_ATTRIBUTE = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_IMPERSONATE = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_INTERNAL_READ = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_INTERNAL_READ_OVFLOW = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_INTERNAL_TRANSCEIVE = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_INTERNAL_WRITE = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_LISTEN = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_PEEK = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_QUERY_CLIENT_PROCESS = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_QUERY_EVENT = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_SET_CLIENT_PROCESS = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_SET_CONNECTION_ATTRIBUTE = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_SET_HANDLE_ATTRIBUTE = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_SET_PIPE_ATTRIBUTE = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_TRANSCEIVE = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_PIPE_WAIT = 0
constant ZIGOSTYPES_WINDOWS_CTL_CODE_SET_REPARSE_POINT = 0
constant ZIGOSTYPES_WINDOWS_CREATEPROCESSERROR = 0
constant ZIGOSTYPES_WINDOWS_DIRECTORY_NOTIFY_INFORMATION_CLASS_MAXIMUM = 0
constant ZIGOSTYPES_WINDOWS_DNS_QUERY_COMPLETION_ROUTINE = 0
constant ZIGOSTYPES_WINDOWS_DNS_QUERY_STANDARD = 0
constant ZIGOSTYPES_WINDOWS_DNS_TYPE_ANY = 0
constant ZIGOSTYPES_WINDOWS_DNS_TYPE_NBSTAT = 0
constant ZIGOSTYPES_WINDOWS_DWORD = 0
constant ZIGOSTYPES_WINDOWS_DWORD64 = 0
constant ZIGOSTYPES_WINDOWS_EXCEPTION_DISPOSITION = 0
constant ZIGOSTYPES_WINDOWS_FILE_CREATE_DISPOSITION_MAXIMUM_DISPOSITION = 0
constant ZIGOSTYPES_WINDOWS_FILE_DISPOSITION_DO_NOT_DELETE = 0
constant ZIGOSTYPES_WINDOWS_FILE_INFORMATION_CLASS_MAXIMUM = 0
constant ZIGOSTYPES_WINDOWS_FILE_MODE_VALID_MAILSLOT_OPTION_FLAGS = 0
constant ZIGOSTYPES_WINDOWS_FILE_MODE_VALID_OPTION_FLAGS = 0
constant ZIGOSTYPES_WINDOWS_FILE_MODE_VALID_PIPE_OPTION_FLAGS = 0
constant ZIGOSTYPES_WINDOWS_FILE_MODE_VALID_SET_OPTION_FLAGS = 0
constant ZIGOSTYPES_WINDOWS_FILE_PIPE_TYPE_VALID_MASK = 0
constant ZIGOSTYPES_WINDOWS_FILE_PIPE_WAIT_FOR_BUFFER_WAIT_FOREVER = 0
constant ZIGOSTYPES_WINDOWS_FILE_SHARE_VALID_FLAGS = 0
constant ZIGOSTYPES_WINDOWS_FLOAT = 0
constant ZIGOSTYPES_WINDOWS_FS_INFORMATION_CLASS_MAXIMUM = 0
constant ZIGOSTYPES_WINDOWS_HEAP_FLAGS_CLASS_MASK = 0
constant ZIGOSTYPES_WINDOWS_HEAP_FLAGS_CREATE_VALID_MASK = 0
constant ZIGOSTYPES_WINDOWS_HEAP_RTL_PARAMETERS_COMMIT_ROUTINE = 0
constant ZIGOSTYPES_WINDOWS_HEAP_RTL_PARAMETERS_SEGMENT_FLG_VALID_FLAGS = 0
constant ZIGOSTYPES_WINDOWS_HEAP_RTL_PARAMETERS_SEGMENT_MEMORY_SOURCE_TYPE_MAX = 0
constant ZIGOSTYPES_WINDOWS_HEAP_RTL_PARAMETERS_SEGMENT_MEMORY_SOURCE_VA_CALLBACKS_ALLOCATE_VIRTUAL_MEMORY_EX_CALLBACK = 0
constant ZIGOSTYPES_WINDOWS_HEAP_RTL_PARAMETERS_SEGMENT_MEMORY_SOURCE_VA_CALLBACKS_FREE_VIRTUAL_MEMORY_EX_CALLBACK = 0
constant ZIGOSTYPES_WINDOWS_HEAP_RTL_PARAMETERS_SEGMENT_MEMORY_SOURCE_VA_CALLBACKS_QUERY_VIRTUAL_MEMORY_CALLBACK = 0
constant ZIGOSTYPES_WINDOWS_HKEY_CLASSES_ROOT = 0
constant ZIGOSTYPES_WINDOWS_HKEY_CURRENT_CONFIG = 0
constant ZIGOSTYPES_WINDOWS_HKEY_CURRENT_USER = 0
constant ZIGOSTYPES_WINDOWS_HKEY_CURRENT_USER_LOCAL_SETTINGS = 0
constant ZIGOSTYPES_WINDOWS_HKEY_DYN_DATA = 0
constant ZIGOSTYPES_WINDOWS_HKEY_LOCAL_MACHINE = 0
constant ZIGOSTYPES_WINDOWS_HKEY_PERFORMANCE_DATA = 0
constant ZIGOSTYPES_WINDOWS_HKEY_PERFORMANCE_NLSTEXT = 0
constant ZIGOSTYPES_WINDOWS_HKEY_PERFORMANCE_TEXT = 0
constant ZIGOSTYPES_WINDOWS_HKEY_USERS = 0
constant ZIGOSTYPES_WINDOWS_INT = 0
constant ZIGOSTYPES_WINDOWS_INVALID_FILE_ATTRIBUTES = 0
constant ZIGOSTYPES_WINDOWS_INVALID_HANDLE_VALUE = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_ACCEPT = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_BIND = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_CONNECT = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_DEFER_ACCEPT = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_ENUM_NETWORK_EVENTS = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_EVENT_SELECT = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_GET_ADDRESS = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_GET_CONNECT_DATA = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_GET_CONNECT_OPTIONS = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_GET_CONTEXT = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_GET_CONTEXT_LENGTH = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_GET_DISCONNECT_DATA = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_GET_DISCONNECT_OPTIONS = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_GET_INFORMATION = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_GET_QOS = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_GET_UNACCEPTED_CONNECT_DATA = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_NO_OPERATION = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_PARTIAL_DISCONNECT = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_POLL = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_QUERY_HANDLES = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_QUERY_RECEIVE_INFO = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_QUEUE_APC = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_RECEIVE = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_RECEIVE_DATAGRAM = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_RECV_MSG = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_RIO = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SEND = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SEND_DATAGRAM = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SET_CONNECT_DATA = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SET_CONNECT_OPTIONS = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SET_CONTEXT = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SET_DISCONNECT_DATA = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SET_DISCONNECT_OPTIONS = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SET_INFORMATION = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SET_QOS = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SIZE_CONNECT_DATA = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SIZE_CONNECT_OPTIONS = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SIZE_DISCONNECT_DATA = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SIZE_DISCONNECT_OPTIONS = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SOCKOPT = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_START_LISTEN = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SUPER_ACCEPT = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_SUPER_CONNECT = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_TRANSMIT_FILE = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_VALIDATE_GROUP = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_WAIT_FOR_LISTEN = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_AFD_WAIT_FOR_LISTEN_LIFO = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_ALLOW_VIA_UIACCESS = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_COMPLETE_IO = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_DISCONNECT_PIPE = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_GET_DISPLAY_SIZE = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_GET_FONT_SIZE = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_GET_SERVER_PID = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_ISSUE_USER_IO = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_LAUNCH_SERVER = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_READ_INPUT = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_READ_IO = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_SET_CURSOR = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_SET_SERVER_INFORMATION = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_UPDATE_DISPLAY = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_CONDRV_WRITE_OUTPUT = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_KSEC_GEN_RANDOM = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_MOUNTMGR_QUERY_DOS_VOLUME_PATH = 0
constant ZIGOSTYPES_WINDOWS_IOCTL_MOUNTMGR_QUERY_POINTS = 0
constant ZIGOSTYPES_WINDOWS_IO_APC_ROUTINE = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_AF_UNIX = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_APPEXECLINK = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_APPXSTRM = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_CSV = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_DATALESS_CIM = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_DEDUP = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_DFM = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_DFS = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_DFSR = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_DRIVE_EXTENDER = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_FILE_PLACEHOLDER = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_FILTER_MANAGER = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_GLOBAL_REPARSE = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_HSM = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_HSM2 = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_IIS_CACHE = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_LX_BLK = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_LX_CHR = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_LX_FIFO = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_LX_STORAGE_SYNC_FOLDER = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_LX_SYMLINK = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_MOUNT_POINT = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_NFS = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_ONEDRIVE = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_PROJFS = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_PROJFS_TOMBSTONE = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_RESERVED_INVALID = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_SIS = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_STORAGE_SYNC = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_SYMLINK = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_UNHANDLED = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_WCI_TOMBSTONE = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_WIM = 0
constant ZIGOSTYPES_WINDOWS_IO_REPARSE_TAG_WOF = 0
constant ZIGOSTYPES_WINDOWS_KAFFINITY = 0
constant ZIGOSTYPES_WINDOWS_KEY_VALUE_INFORMATION_CLASS_MAX = 0
constant ZIGOSTYPES_WINDOWS_KPRIORITY = 0
constant ZIGOSTYPES_WINDOWS_LANGID = 0
constant ZIGOSTYPES_WINDOWS_LONG = 0
constant ZIGOSTYPES_WINDOWS_LONGLONG = 0
constant ZIGOSTYPES_WINDOWS_LONG_PTR = 0
constant ZIGOSTYPES_WINDOWS_LPCTSTR = 0
constant ZIGOSTYPES_WINDOWS_LPSTR = 0
constant ZIGOSTYPES_WINDOWS_LPTSTR = 0
constant ZIGOSTYPES_WINDOWS_LPVOID = 0
constant ZIGOSTYPES_WINDOWS_LPWSTR = 0
constant ZIGOSTYPES_WINDOWS_MAXIMUM_REPARSE_DATA_BUFFER_SIZE = 16384
constant ZIGOSTYPES_WINDOWS_MEM_ALLOCATE__ = 0
constant ZIGOSTYPES_WINDOWS_MEM_EXTENDED_PARAMETER_TYPE_MAX = 0
constant ZIGOSTYPES_WINDOWS_OBJECT_ATTRIBUTES_FLAGS_VALID_ATTRIBUTES = 0
constant ZIGOSTYPES_WINDOWS_OBJECT_INFORMATION_CLASS_MAX = 0
constant ZIGOSTYPES_WINDOWS_PCTSTR = 0
constant ZIGOSTYPES_WINDOWS_PTSTR = 0
constant ZIGOSTYPES_WINDOWS_PVOID = 0
constant ZIGOSTYPES_WINDOWS_PWSTR = 0
constant ZIGOSTYPES_WINDOWS_REG_VALUETYPE_DWORD_LITTLE_ENDIAN = 0
constant ZIGOSTYPES_WINDOWS_REG_VALUETYPE_QWORD_LITTLE_ENDIAN = 0
constant ZIGOSTYPES_WINDOWS_RTL_RUN_ONCE_INIT = 0
constant ZIGOSTYPES_WINDOWS_REMOVEDOTDIRSERROR = 0
constant ZIGOSTYPES_WINDOWS_SEC_IMAGE_NO_EXECUTE = 0
constant ZIGOSTYPES_WINDOWS_SHORT = 0
constant ZIGOSTYPES_WINDOWS_SIZE_T = 0
constant ZIGOSTYPES_WINDOWS_SRWLOCK_INIT = 0
constant ZIGOSTYPES_WINDOWS_TCHAR = 0
constant ZIGOSTYPES_WINDOWS_THREAD_CREATE_FLAGS_NONE = 0
constant ZIGOSTYPES_WINDOWS_THREAD_START_ROUTINE = 0
constant ZIGOSTYPES_WINDOWS_UCHAR = 0
constant ZIGOSTYPES_WINDOWS_UINT = 0
constant ZIGOSTYPES_WINDOWS_ULONG = 0
constant ZIGOSTYPES_WINDOWS_ULONG64 = 0
constant ZIGOSTYPES_WINDOWS_ULONGLONG = 0
constant ZIGOSTYPES_WINDOWS_ULONG_PTR = 0
constant ZIGOSTYPES_WINDOWS_UNICODE_STRING = 0
constant ZIGOSTYPES_WINDOWS_USER_THREAD_START_ROUTINE = 0
constant ZIGOSTYPES_WINDOWS_USHORT = 0
constant ZIGOSTYPES_WINDOWS_VIRTUAL_MEMORY_INFORMATION_CLASS_MAX = 0
constant ZIGOSTYPES_WINDOWS_WCHAR = 0
constant ZIGOSTYPES_WINDOWS_WORD = 0
constant ZIGOSTYPES_WINDOWS_CURRENT_PROCESS = 0
constant ZIGOSTYPES_WINDOWS_WS2_32_ADDRESS_FAMILY = 0
constant ZIGOSTYPES_WINDOWS_WS2_32_AF__ = 25
constant ZIGOSTYPES_WINDOWS_WS2_32_GROUP = 0
