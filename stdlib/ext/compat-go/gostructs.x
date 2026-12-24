// X standard library compatibility layer: Go structs (module gostructs)
//
// structs.HostLayout is a zero-sized marker type that tells the Go compiler a
// struct uses the host's native memory layout (for cgo/unsafe interop).  X has
// no unsafe struct layout control, so GoHostLayout is a plain marker record
// carrying one reserved integer field; it can be embedded in records that
// mirror foreign layouts as documentation.  It has no runtime effect.

module gostructs

record GoHostLayout {
    reserved: integer,
}

function gostructs_host_layout() -> GoHostLayout {
    return GoHostLayout(reserved: 0)
}
