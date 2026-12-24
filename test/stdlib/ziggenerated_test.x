import testing
import zigostypes
import zigctypes
import zigposixtypes
import zigelfdecl
import zigcoffdecl
import zigmachodecl
import zigdwarfdecl
import zigpdbdecl
import zigcryptodecl
import zigcompressdecl
import zighttpdecl
import zigprocessdecl
import zigmathdecl
import zigcollsdecl
import zigotherdecl
import zigcompressapi
import zigplatapi
function main() {
    testing.equal(ZigOsType_emscripten(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").code, 0)
    testing.equal(ZigCType_AF_SUN(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").code, 0)
    testing.equal(ZigPosixType_ACCMODE(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").code, 0)
    testing.equal(ZigElfDecl_Addr(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").value, 0)
    testing.equal(ZigCoffDecl_ArchiveMemberHeader(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").value, 0)
    testing.equal(ZigMachODecl_BlobIndex(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").value, 0)
    testing.equal(ZigDwarfDecl_AT(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").value, 0)
    testing.equal(ZigPdbDecl_BinaryAnnotationOpcode(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").value, 0)
    testing.equal(ZigCryptoDecl_Certificate(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").value, 0)
    testing.equal(ZigCompressDecl_flate(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").value, 0)
    testing.equal(ZigHttpDecl_Component(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").value, 0)
    testing.equal(ZigProcessDecl_ArgExpansion(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").value, 0)
    testing.equal(ZigMathDecl_CompareOperator(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").value, 0)
    testing.equal(ZigCollsDecl_Ascon(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").value, 0)
    testing.equal(ZigOtherDecl_Node(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "").value, 0)
    let root = ZigOtherRoot_ArrayList(value: 7)
    testing.equal(root.value, 7)
    testing.equal(zigcompressapi.tar_set_root("/a/b/"), "/a/b")
    testing.is_false(zigcompressapi.zip_need_zip64(10, 1000))
    testing.is_true(zigcompressapi.zip_need_zip64(70000, 1000))
    testing.is_true(zigcompressapi.zip_need_zip64(10, 4294967295))
    let aligned = zigplatapi.coff_set_alignment(0, 5)
    testing.equal(aligned, 5 << 20)
    testing.equal(zigplatapi.coff_set_alignment(aligned, 2), 2 << 20)
    let lookup = ZigCoffDecl_ImportLookupTableEntry(value: 1, code: 0, handle: 0, ptr: 0, size: 0, message: "")
    testing.equal(lookup.value, 1)
    let tls = ZigCoffDecl_TlsDirectoryEntry(value: 2, code: 0, handle: 0, ptr: 0, size: 0, message: "")
    testing.equal(tls.value, 2)
    let reloc = ZigCoffDecl_RelocationType(value: 3, code: 0, handle: 0, ptr: 0, size: 0, message: "")
    testing.equal(reloc.value, 3)
    print("ziggenerated ok")
}
