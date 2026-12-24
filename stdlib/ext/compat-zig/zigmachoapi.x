// X standard library compatibility layer: Mach-O section helpers
// (module zigmachoapi)

module zigmachoapi

record ZigMachOSection64 {
    sectname: string,
    segname: string,
    addr: integer,
    size: integer,
    offset: integer,
    align: integer,
    reloff: integer,
    nreloc: integer,
    flags: integer,
}

function zigmachoapi_section_64(section: ZigMachOSection64, field: integer) -> integer {
    if field == 0 then { return section.addr }
    if field == 1 then { return section.size }
    if field == 2 then { return section.offset }
    if field == 3 then { return section.align }
    if field == 4 then { return section.reloff }
    if field == 5 then { return section.nreloc }
    if field == 6 then { return section.flags }
    return 0
}
