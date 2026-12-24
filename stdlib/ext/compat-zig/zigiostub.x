// X standard library: std.Io backend stubs and helpers (module zigiostub)
//
// Tests/backends mirroring std.Io's failing and unreachable vtable entries.
// Failing entries return a Result error; unreachable entries abort via
// testing.fail (matching Zig unreachable); disabled entries report an
// unsupported error. Real wrappers are provided for random/operate/async/
// concurrent/check_cancel using crypto, threadx and sync primitives.

module zigiostub

import bytes
import crypto
import errors
import testing
import threadx

function zigiostub_error(name: string) -> Error {
    return errors.new(kind: ErrorKind.unsupported, message: "std.Io backend: " + name)
}

function zigiostub_fail_result(name: string) -> Result<unit, Error> {
    return Result.error(problem: zigiostub_error(name))
}

function zigiostub_random(count: integer) -> Result<Bytes, Error> {
    return crypto.random_bytes(count)
}

function zigiostub_operate<T>(action: function() -> T) -> T {
    return action()
}

function zigiostub_async<T>(action: function() -> T) -> Result<ThreadHandle, Error> {
    return threadx.spawn(action)
}

function zigiostub_concurrent<T>(action: function() -> T) -> Result<ThreadHandle, Error> {
    return threadx.spawn(action)
}

function zigiostub_check_cancel() -> boolean { return false }
function zigiostub_failing(args: [string]) -> Result<unit, Error> { return zigiostub_fail_result("failing") }

function zigiostub_failingClockResolution(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingClockResolution")
}
function zigiostub_failingConcurrent(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingConcurrent")
}
function zigiostub_failingDirAccess(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirAccess")
}
function zigiostub_failingDirCreateDir(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirCreateDir")
}
function zigiostub_failingDirCreateDirPath(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirCreateDirPath")
}
function zigiostub_failingDirCreateDirPathOpen(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirCreateDirPathOpen")
}
function zigiostub_failingDirCreateFile(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirCreateFile")
}
function zigiostub_failingDirCreateFileAtomic(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirCreateFileAtomic")
}
function zigiostub_failingDirDeleteDir(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirDeleteDir")
}
function zigiostub_failingDirDeleteFile(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirDeleteFile")
}
function zigiostub_failingDirHardLink(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirHardLink")
}
function zigiostub_failingDirOpenDir(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirOpenDir")
}
function zigiostub_failingDirOpenFile(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirOpenFile")
}
function zigiostub_failingDirReadLink(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirReadLink")
}
function zigiostub_failingDirRealPath(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirRealPath")
}
function zigiostub_failingDirRealPathFile(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirRealPathFile")
}
function zigiostub_failingDirRename(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirRename")
}
function zigiostub_failingDirRenamePreserve(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirRenamePreserve")
}
function zigiostub_failingDirSetFileOwner(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirSetFileOwner")
}
function zigiostub_failingDirSetFilePermissions(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirSetFilePermissions")
}
function zigiostub_failingDirSetOwner(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirSetOwner")
}
function zigiostub_failingDirSetPermissions(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirSetPermissions")
}
function zigiostub_failingDirStat(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirStat")
}
function zigiostub_failingDirStatFile(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirStatFile")
}
function zigiostub_failingDirSymLink(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingDirSymLink")
}
function zigiostub_failingFileDowngradeLock(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileDowngradeLock")
}
function zigiostub_failingFileHardLink(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileHardLink")
}
function zigiostub_failingFileLength(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileLength")
}
function zigiostub_failingFileLock(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileLock")
}
function zigiostub_failingFileMemoryMapCreate(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileMemoryMapCreate")
}
function zigiostub_failingFileReadPositional(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileReadPositional")
}
function zigiostub_failingFileRealPath(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileRealPath")
}
function zigiostub_failingFileSeekBy(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileSeekBy")
}
function zigiostub_failingFileSeekTo(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileSeekTo")
}
function zigiostub_failingFileSetLength(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileSetLength")
}
function zigiostub_failingFileSetOwner(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileSetOwner")
}
function zigiostub_failingFileSetPermissions(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileSetPermissions")
}
function zigiostub_failingFileStat(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileStat")
}
function zigiostub_failingFileSync(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileSync")
}
function zigiostub_failingFileTryLock(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileTryLock")
}
function zigiostub_failingFileWritePositional(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingFileWritePositional")
}
function zigiostub_failingGroupConcurrent(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingGroupConcurrent")
}
function zigiostub_failingInheritParentDir(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingInheritParentDir")
}
function zigiostub_failingInheritParentFile(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingInheritParentFile")
}
function zigiostub_failingNetAccept(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingNetAccept")
}
function zigiostub_failingNetBindIp(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingNetBindIp")
}
function zigiostub_failingNetConnectIp(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingNetConnectIp")
}
function zigiostub_failingNetConnectUnix(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingNetConnectUnix")
}
function zigiostub_failingNetInterfaceNameResolve(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingNetInterfaceNameResolve")
}
function zigiostub_failingNetListenIp(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingNetListenIp")
}
function zigiostub_failingNetListenUnix(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingNetListenUnix")
}
function zigiostub_failingNetLookup(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingNetLookup")
}
function zigiostub_failingNetShutdown(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingNetShutdown")
}
function zigiostub_failingNetSocketCreatePair(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingNetSocketCreatePair")
}
function zigiostub_failingNetWriteFile(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingNetWriteFile")
}
function zigiostub_failingOperate(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingOperate")
}
function zigiostub_failingProcessCurrentPath(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingProcessCurrentPath")
}
function zigiostub_failingProcessExecutableOpen(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingProcessExecutableOpen")
}
function zigiostub_failingProcessExecutablePath(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingProcessExecutablePath")
}
function zigiostub_failingProcessReplace(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingProcessReplace")
}
function zigiostub_failingProcessSetCurrentDir(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingProcessSetCurrentDir")
}
function zigiostub_failingProcessSetCurrentPath(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingProcessSetCurrentPath")
}
function zigiostub_failingProcessSpawn(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingProcessSpawn")
}
function zigiostub_failingProgressParentFile(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingProgressParentFile")
}
function zigiostub_failingRandomSecure(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("failingRandomSecure")
}
function zigiostub_noAsync(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noAsync")
}
function zigiostub_noCrashHandler(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noCrashHandler")
}
function zigiostub_noDirRead(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noDirRead")
}
function zigiostub_noDirSetTimestamps(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noDirSetTimestamps")
}
function zigiostub_noFileSetTimestamps(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noFileSetTimestamps")
}
function zigiostub_noFileWriteFilePositional(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noFileWriteFilePositional")
}
function zigiostub_noFileWriteFileStreaming(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noFileWriteFileStreaming")
}
function zigiostub_noFutexWait(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noFutexWait")
}
function zigiostub_noFutexWaitUncancelable(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noFutexWaitUncancelable")
}
function zigiostub_noFutexWake(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noFutexWake")
}
function zigiostub_noGroupAsync(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noGroupAsync")
}
function zigiostub_noNow(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noNow")
}
function zigiostub_noRandom(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noRandom")
}
function zigiostub_noSleep(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noSleep")
}
function zigiostub_noTryLockStderr(args: [string]) -> Result<unit, Error> {
    return zigiostub_fail_result("noTryLockStderr")
}
function zigiostub_unreachableAwait(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableAwait")
}
function zigiostub_unreachableBatchAwaitAsync(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableBatchAwaitAsync")
}
function zigiostub_unreachableBatchAwaitConcurrent(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableBatchAwaitConcurrent")
}
function zigiostub_unreachableBatchCancel(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableBatchCancel")
}
function zigiostub_unreachableCancel(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableCancel")
}
function zigiostub_unreachableCheckCancel(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableCheckCancel")
}
function zigiostub_unreachableChildKill(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableChildKill")
}
function zigiostub_unreachableChildWait(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableChildWait")
}
function zigiostub_unreachableDirClose(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableDirClose")
}
function zigiostub_unreachableFileClose(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableFileClose")
}
function zigiostub_unreachableFileEnableAnsiEscapeCodes(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableFileEnableAnsiEscapeCodes")
}
function zigiostub_unreachableFileIsTty(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableFileIsTty")
}
function zigiostub_unreachableFileMemoryMapDestroy(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableFileMemoryMapDestroy")
}
function zigiostub_unreachableFileMemoryMapRead(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableFileMemoryMapRead")
}
function zigiostub_unreachableFileMemoryMapSetLength(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableFileMemoryMapSetLength")
}
function zigiostub_unreachableFileMemoryMapWrite(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableFileMemoryMapWrite")
}
function zigiostub_unreachableFileSupportsAnsiEscapeCodes(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableFileSupportsAnsiEscapeCodes")
}
function zigiostub_unreachableFileUnlock(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableFileUnlock")
}
function zigiostub_unreachableGroupAwait(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableGroupAwait")
}
function zigiostub_unreachableGroupCancel(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableGroupCancel")
}
function zigiostub_unreachableLockStderr(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableLockStderr")
}
function zigiostub_unreachableNetClose(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableNetClose")
}
function zigiostub_unreachableNetInterfaceName(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableNetInterfaceName")
}
function zigiostub_unreachableRecancel(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableRecancel")
}
function zigiostub_unreachableSwapCancelProtection(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableSwapCancelProtection")
}
function zigiostub_unreachableUnlockStderr(args: [string]) -> unit {
    testing.fail("unreachable: std.Io unreachableUnlockStderr")
}
