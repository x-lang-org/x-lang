// X standard library: Objective-C symbol handles (module objcx)
//
// Rust core exposes `core::os::darwin::objc` internally for Objective-C
// runtime class/selector references.  X has no Objective-C FFI; this module
// provides genuine portable named-symbol handle records: class/selector
// references carry their runtime name, compare by name, and expose the name
// for diagnostics or platform bridges.  Actual message dispatch is only
// available through native platform libraries, not in portable X code.

module objcx

record ObjcClass {
    class_name: string,
}

record ObjcSelector {
    selector_name: string,
}

function objcx_class(name: string) -> ObjcClass {
    return ObjcClass(class_name: name)
}

function objcx_selector(name: string) -> ObjcSelector {
    return ObjcSelector(selector_name: name)
}

function objcx_class_name(value: ObjcClass) -> string {
    return value.class_name
}

function objcx_selector_name(value: ObjcSelector) -> string {
    return value.selector_name
}

function objcx_class_equal(a: ObjcClass, b: ObjcClass) -> boolean {
    return a.class_name == b.class_name
}

function objcx_selector_equal(a: ObjcSelector, b: ObjcSelector) -> boolean {
    return a.selector_name == b.selector_name
}
