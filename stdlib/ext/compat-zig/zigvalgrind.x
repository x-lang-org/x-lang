// X standard library: Valgrind client request surface (module zigvalgrind)
//
// Pure-X fallback matching Zig's !valgrind_support behavior: client requests
// return their default value, so runningOnValgrind() reports 0. ToolBase/IsTool
// are computed exactly as in std.valgrind. Request-code constants mirror the
// Valgrind client request enumeration.

module zigvalgrind

import format

choice ZigValgrindClientRequest {
    running_on_valgrind,
    discard_translations,
    client_call0,
    client_call1,
    client_call2,
    client_call3,
    count_errors,
    gdb_monitor_command,
    malloclike_block,
    resizeinplace_block,
    freelike_block,
    create_mempool,
    destroy_mempool,
    mempool_alloc,
    mempool_free,
    mempool_trim,
    move_mempool,
    mempool_change,
    mempool_exists,
    printf_request,
    printf_backtrace,
    stack_register,
    stack_deregister,
    stack_change,
    map_ip_to_srcloc,
    change_err_disablement,
    inner_threads,
}

record ZigValgrindMempoolFlags {
    value: integer,
}

record ZigValgrindMemcheck {
    name: string,
}

record ZigValgrindCallgrind {
    name: string,
}

record ZigValgrindCachegrind {
    name: string,
}

constant ZIGVALGRIND_MEMPOOL_AUTO_FREE = 1
constant ZIGVALGRIND_MEMPOOL_META_POOL = 2

function zigvalgrind_do_client_request(default_value: integer, request: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer) -> integer {
    return default_value
}

function zigvalgrind_tool_base(base: string) -> integer {
    let mutable first = 0
    let mutable second = 0
    if base.length() > 0 then { first = (base[0] as integer) & 255 }
    if base.length() > 1 then { second = (base[1] as integer) & 255 }
    return (first << 24) | (second << 16)
}

function zigvalgrind_is_tool(base: string, code: integer) -> boolean {
    return zigvalgrind_tool_base(base) == (code & 0xffff0000)
}

function zigvalgrind_running_on_valgrind() -> integer { return 0 }
function zigvalgrind_count_errors() -> integer { return 0 }
function zigvalgrind_doClientRequest(default_value: integer, request: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer) -> integer {
    return zigvalgrind_do_client_request(default_value, request, a1, a2, a3, a4, a5)
}
function zigvalgrind_ToolBase(base: string) -> integer { return zigvalgrind_tool_base(base) }
function zigvalgrind_IsTool(base: string, code: integer) -> boolean { return zigvalgrind_is_tool(base, code) }
function zigvalgrind_discardTranslations(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_innerThreads(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_nonSimdCall0(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_nonSimdCall1(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_nonSimdCall2(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_nonSimdCall3(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_mallocLikeBlock(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_resizeInPlaceBlock(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_freeLikeBlock(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_createMempool(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_destroyMempool(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_mempoolAlloc(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_mempoolFree(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_mempoolTrim(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_moveMempool(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_mempoolChange(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_mempoolExists(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_monitorCommand(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_stackRegister(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_stackDeregister(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_stackChange(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_mapIpToSrcloc(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_enableErrorReporting(arg0: [integer]) -> integer { return 0 }
function zigvalgrind_disableErrorReporting(arg0: [integer]) -> integer { return 0 }

function zigvalgrind_cachegrind_startInstrumentation(args: [integer]) -> integer { return 0 }
function zigvalgrind_cachegrind_stopInstrumentation(args: [integer]) -> integer { return 0 }

function zigvalgrind_callgrind_dumpStats(args: [integer]) -> integer { return 0 }
function zigvalgrind_callgrind_dumpStatsAt(args: [integer]) -> integer { return 0 }
function zigvalgrind_callgrind_startInstrumentation(args: [integer]) -> integer { return 0 }
function zigvalgrind_callgrind_stopInstrumentation(args: [integer]) -> integer { return 0 }
function zigvalgrind_callgrind_toggleCollect(args: [integer]) -> integer { return 0 }
function zigvalgrind_callgrind_zeroStats(args: [integer]) -> integer { return 0 }

function zigvalgrind_memcheck_checkMemIsAddressable(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_checkMemIsDefined(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_countLeakBlocks(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_countLeaks(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_createBlock(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_disableAddrErrorReportingInRange(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_discard(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_doAddedLeakCheck(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_doChangedLeakCheck(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_doLeakCheck(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_doQuickLeakCheck(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_enableAddrErrorReportingInRange(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_getVbits(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_makeMemDefined(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_makeMemDefinedIfAddressable(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_makeMemNoAccess(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_makeMemUndefined(args: [integer]) -> integer { return 0 }
function zigvalgrind_memcheck_setVbits(args: [integer]) -> integer { return 0 }
