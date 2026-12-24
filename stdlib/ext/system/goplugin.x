// X standard library compatibility layer: Go plugin (module goplugin)
//
// Real dynamic loading through the runtime primitives:
//   _runtime_os_dlopen(path)        -> native library handle (0 on failure)
//   _runtime_os_dlsym(handle, name) -> symbol address (0 when not found)
//   _runtime_os_dlclose(handle)     -> 0 on success
// On Windows these call LoadLibraryW / GetProcAddress / FreeLibrary; on
// POSIX dlopen / dlsym / dlclose.  plugin.Open therefore actually loads a
// shared library, Plugin.Lookup resolves exported symbol addresses, and the
// helper close unloads it.  X has no foreign-function call syntax, so a
// resolved Symbol carries its integer address (GoPluginSymbol) rather than
// a callable function value; callers can inspect the address or pass it to
// other native facilities.

module goplugin

import errors

record GoPlugin {
    handle: integer,
    path: string,
}

record GoPluginSymbol {
    address: integer,
}

function goplugin_open(path: string) -> Result<GoPlugin, Error> {
    let handle = _runtime_os_dlopen(path)
    if handle == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.not_found,
            message: "plugin.Open(\"{path}\"): cannot open shared object"))
    }
    return Result.ok(value: GoPlugin(handle: handle, path: path))
}

function goplugin_lookup(plugin: GoPlugin, name: string) -> Result<GoPluginSymbol, Error> {
    if plugin.handle == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_state,
            message: "plugin: plugin is closed"))
    }
    let address = _runtime_os_dlsym(plugin.handle, name)
    if address == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.not_found,
            message: "plugin: symbol {name} not found in plugin {plugin.path}"))
    }
    return Result.ok(value: GoPluginSymbol(address: address))
}

function goplugin_close(plugin: GoPlugin) -> Result<unit, Error> {
    if plugin.handle == 0 then {
        return Result.ok(value: ())
    }
    let status = _runtime_os_dlclose(plugin.handle)
    if status != 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.other,
            message: "plugin: failed to close {plugin.path}"))
    }
    return Result.ok(value: ())
}

function goplugin_symbol_address(symbol: GoPluginSymbol) -> integer {
    return symbol.address
}
