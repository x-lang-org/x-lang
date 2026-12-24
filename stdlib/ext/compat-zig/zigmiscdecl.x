// X standard library: std.zig utility declaration records (module zigmiscdecl)
//
// Record declarations for compiler-internal std.zig structures (server/client
// protocol messages, Zoir, libc/pkg-config/SDK installation metadata) whose
// full implementation is outside the pure-X compiler-runtime surface.

module zigmiscdecl

record ZigMiscDecl_AllocPrintCmdOptions {
    value: string,
    code: integer,
}
record ZigMiscDecl_Ast {
    value: string,
    code: integer,
}
record ZigMiscDecl_AstGen {
    value: string,
    code: integer,
}
record ZigMiscDecl_AstRlAnnotate {
    value: string,
    code: integer,
}
record ZigMiscDecl_AstRlAnnotate_RlNeededSet {
    value: string,
    code: integer,
}
record ZigMiscDecl_BinNameOptions {
    value: string,
    code: integer,
}
record ZigMiscDecl_BuildExeSubprocessError {
    message: string,
}
record ZigMiscDecl_BuildExeSubprocessOptions {
    value: string,
    code: integer,
}
record ZigMiscDecl_BuildExeSubprocessResult {
    value: string,
    code: integer,
}
record ZigMiscDecl_BuiltinFn {
    value: string,
    code: integer,
}
record ZigMiscDecl_BuiltinFn_EvalToError {
    message: string,
}
record ZigMiscDecl_BuiltinFn_Tag {
    value: string,
    code: integer,
}
record ZigMiscDecl_ClangCliParam_Syntax {
    value: string,
    code: integer,
}
record ZigMiscDecl_ClangCliParam_ZigEquivalent {
    value: string,
    code: integer,
}
record ZigMiscDecl_Client {
    value: string,
    code: integer,
}
record ZigMiscDecl_Client_Message {
    value: string,
    code: integer,
}
record ZigMiscDecl_Client_Message_Arg {
    value: string,
    code: integer,
}
record ZigMiscDecl_Client_Message_BuildSteps {
    value: string,
    code: integer,
}
record ZigMiscDecl_Client_Message_BuildSteps_Flags {
    value: string,
    code: integer,
}
record ZigMiscDecl_Client_Message_Header {
    value: string,
    code: integer,
}
record ZigMiscDecl_Client_Message_Tag {
    value: string,
    code: integer,
}
record ZigMiscDecl_Color {
    value: string,
    code: integer,
}
record ZigMiscDecl_CompressDebugSections {
    value: string,
    code: integer,
}
record ZigMiscDecl_Directories_InitOptions {
    value: string,
    code: integer,
}
record ZigMiscDecl_EmitArtifact {
    value: string,
    code: integer,
}
record ZigMiscDecl_EnvVar {
    value: string,
    code: integer,
}
record ZigMiscDecl_LibCDirs {
    value: string,
    code: integer,
}
record ZigMiscDecl_LibCInstallation {
    value: string,
    code: integer,
}
record ZigMiscDecl_LibCInstallation_CCPrintFileNameOptions {
    value: string,
    code: integer,
}
record ZigMiscDecl_LibCInstallation_CrtBasenames {
    value: string,
    code: integer,
}
record ZigMiscDecl_LibCInstallation_CrtBasenames_GetArgs {
    value: string,
    code: integer,
}
record ZigMiscDecl_LibCInstallation_CrtPaths {
    value: string,
    code: integer,
}
record ZigMiscDecl_LibCInstallation_FindError {
    message: string,
}
record ZigMiscDecl_LibCInstallation_FindNativeOptions {
    value: string,
    code: integer,
}
record ZigMiscDecl_LtoMode {
    value: string,
    code: integer,
}
record ZigMiscDecl_ParsedCharLiteral {
    value: string,
    code: integer,
}
record ZigMiscDecl_PkgConfig {
    value: string,
    code: integer,
}
record ZigMiscDecl_PkgConfig_Diagnostic {
    value: string,
    code: integer,
}
record ZigMiscDecl_PkgConfig_InitError {
    message: string,
}
record ZigMiscDecl_PkgConfig_ParseError {
    message: string,
}
record ZigMiscDecl_PkgConfig_Parsed {
    value: string,
    code: integer,
}
record ZigMiscDecl_PkgConfig_Pkg {
    value: string,
    code: integer,
}
record ZigMiscDecl_RcIncludes {
    value: string,
    code: integer,
}
record ZigMiscDecl_SanitizeC {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_BuildStepCompleted {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_BuildStepCompleted_Status {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_Config {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_Config_Flags {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_EmitDigest {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_EmitDigest_Flags {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_ErrorBundle {
    message: string,
}
record ZigMiscDecl_Server_Message_GeneratedFile {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_Handshake {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_Handshake_Flags {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_Header {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_InputDir {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_PathPrefix {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_Tag {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_TestMetadata {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_TestResults {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_TestResults_Flags {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_TestResults_Status {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_TimeReport {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_Message_TimeReport_Flags {
    value: string,
    code: integer,
}
record ZigMiscDecl_Server_TestMetadata {
    value: string,
    code: integer,
}
record ZigMiscDecl_SrcHash {
    value: string,
    code: integer,
}
record ZigMiscDecl_SrcHasher {
    value: string,
    code: integer,
}
record ZigMiscDecl_StringEscapeWriter {
    value: string,
    code: integer,
}
record ZigMiscDecl_SubprocessCommand {
    value: string,
    code: integer,
}
record ZigMiscDecl_Subsystem {
    value: string,
    code: integer,
}
record ZigMiscDecl_Token {
    value: string,
    code: integer,
}
record ZigMiscDecl_TokenSmith {
    value: string,
    code: integer,
}
record ZigMiscDecl_Tokenizer {
    value: string,
    code: integer,
}
record ZigMiscDecl_WindowsSdk {
    value: string,
    code: integer,
}
record ZigMiscDecl_WindowsSdk_Installation {
    value: string,
    code: integer,
}
record ZigMiscDecl_Zir {
    value: string,
    code: integer,
}
record ZigMiscDecl_Zoir {
    value: string,
    code: integer,
}
record ZigMiscDecl_Zoir_CompileError {
    message: string,
}
record ZigMiscDecl_Zoir_CompileError_Note {
    message: string,
}
record ZigMiscDecl_Zoir_Header {
    value: string,
    code: integer,
}
record ZigMiscDecl_Zoir_Node {
    value: string,
    code: integer,
}
record ZigMiscDecl_Zoir_Node_Index {
    value: string,
    code: integer,
}
record ZigMiscDecl_Zoir_Node_Index_Range {
    value: string,
    code: integer,
}
record ZigMiscDecl_Zoir_Node_Repr {
    value: string,
    code: integer,
}
record ZigMiscDecl_Zoir_Node_Repr_Tag {
    value: string,
    code: integer,
}
record ZigMiscDecl_Zoir_NullTerminatedString {
    value: string,
    code: integer,
}
record ZigMiscDecl_ZonGen_Options {
    value: string,
    code: integer,
}
record ZigMiscDecl_allocPrintCmd {
    value: string,
    code: integer,
}
record ZigMiscDecl_buildExeSubprocess {
    value: string,
    code: integer,
}
record ZigMiscDecl_llvm {
    value: string,
    code: integer,
}
record ZigMiscDecl_printAstErrorsToStderr {
    message: string,
}
record ZigMiscDecl_putAstErrorsIntoBundle {
    message: string,
}
record ZigMiscDecl_system {
    value: string,
    code: integer,
}
record ZigMiscDecl_system_AbiAndDynamicLinkerFromFileError {
    message: string,
}
record ZigMiscDecl_system_DetectError {
    message: string,
}
record ZigMiscDecl_system_Executor {
    value: string,
    code: integer,
}
record ZigMiscDecl_system_GetExternalExecutorOptions {
    value: string,
    code: integer,
}
record ZigMiscDecl_target {
    value: string,
    code: integer,
}
