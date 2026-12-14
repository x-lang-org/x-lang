package atomic

import (
	gatomic "sync/atomic"
	"unsafe"
)

func GoCas(ptr *uint32, old, new uint32) bool {
	return gatomic.CompareAndSwapUint32(ptr, old, new)
}

func GoCasP1(ptr *unsafe.Pointer, old, new unsafe.Pointer) bool {
	return gatomic.CompareAndSwapPointer(ptr, old, new)
}

func GoCasInt32(ptr *int32, old, new int32) bool {
	return gatomic.CompareAndSwapInt32(ptr, old, new)
}

func GoCasInt64(ptr *int64, old, new int64) bool {
	return gatomic.CompareAndSwapInt64(ptr, old, new)
}

func GoCasUintptr(ptr *uintptr, old, new uintptr) bool {
	return gatomic.CompareAndSwapUintptr(ptr, old, new)
}

func GoStoreInt32(ptr *int32, new int32) {
	gatomic.StoreInt32(ptr, new)
}

func GoStoreInt64(ptr *int64, new int64) {
	gatomic.StoreInt64(ptr, new)
}

func GoStoreUintptr(ptr *uintptr, new uintptr) {
	gatomic.StoreUintptr(ptr, new)
}

func GoLoadUintptr(ptr *uintptr) uintptr {
	return gatomic.LoadUintptr(ptr)
}

func GoLoadUint(ptr *uint) uint {
	if unsafe.Sizeof(uintptr(0)) == 8 {
		return uint(gatomic.LoadUint64((*uint64)(unsafe.Pointer(ptr))))
	}
	return uint(gatomic.LoadUint32((*uint32)(unsafe.Pointer(ptr))))
}

func GoLoadInt32(ptr *int32) int32 {
	return gatomic.LoadInt32(ptr)
}

func GoLoadInt64(ptr *int64) int64 {
	return gatomic.LoadInt64(ptr)
}

func GoXaddInt32(ptr *int32, delta int32) int32 {
	return gatomic.AddInt32(ptr, delta)
}

func GoXaddInt64(ptr *int64, delta int64) int64 {
	return gatomic.AddInt64(ptr, delta)
}

func GoXchgInt32(ptr *int32, new int32) int32 {
	return gatomic.SwapInt32(ptr, new)
}

func GoXchgInt64(ptr *int64, new int64) int64 {
	return gatomic.SwapInt64(ptr, new)
}

func GoStorePointer(ptr *unsafe.Pointer, new unsafe.Pointer) {
	gatomic.StorePointer(ptr, new)
}

func GoCasPointer(ptr *unsafe.Pointer, old, new unsafe.Pointer) bool {
	return gatomic.CompareAndSwapPointer(ptr, old, new)
}

func GoXadd(ptr *uint32, delta int32) uint32 {
	return gatomic.AddUint32(ptr, uint32(delta))
}

func GoXadd64(ptr *uint64, delta int64) uint64 {
	return gatomic.AddUint64(ptr, uint64(delta))
}

func GoXaddUintptr(ptr *uintptr, delta uintptr) uintptr {
	return gatomic.AddUintptr(ptr, delta)
}

func GoXchg(ptr *uint32, new uint32) uint32 {
	return gatomic.SwapUint32(ptr, new)
}

func GoXchg64(ptr *uint64, new uint64) uint64 {
	return gatomic.SwapUint64(ptr, new)
}

func GoXchgUintptr(ptr *uintptr, new uintptr) uintptr {
	return gatomic.SwapUintptr(ptr, new)
}

func GoLoad(ptr *uint32) uint32 {
	return gatomic.LoadUint32(ptr)
}

func GoLoad64(ptr *uint64) uint64 {
	return gatomic.LoadUint64(ptr)
}

func GoLoadP(ptr unsafe.Pointer) unsafe.Pointer {
	return gatomic.LoadPointer((*unsafe.Pointer)(ptr))
}

func GoAnd32(ptr *uint32, val uint32) uint32 {
	return gatomic.AndUint32(ptr, val)
}

func GoOr32(ptr *uint32, val uint32) uint32 {
	return gatomic.OrUint32(ptr, val)
}

func GoAnd64(ptr *uint64, val uint64) uint64 {
	return gatomic.AndUint64(ptr, val)
}

func GoOr64(ptr *uint64, val uint64) uint64 {
	return gatomic.OrUint64(ptr, val)
}

func GoAndUintptr(ptr *uintptr, val uintptr) uintptr {
	return gatomic.AndUintptr(ptr, val)
}

func GoOrUintptr(ptr *uintptr, val uintptr) uintptr {
	return gatomic.OrUintptr(ptr, val)
}

func GoCas64(ptr *uint64, old, new uint64) bool {
	return gatomic.CompareAndSwapUint64(ptr, old, new)
}

func GoStore(ptr *uint32, val uint32) {
	gatomic.StoreUint32(ptr, val)
}

func GoStore8(ptr *uint8, val uint8) {
	addr := uintptr(unsafe.Pointer(ptr))
	aligned := (*uint32)(unsafe.Pointer(addr &^ 3))
	shift := (addr & 3) * 8
	mask := uint32(0xFF) << shift
	word := uint32(val) << shift
	for {
		old := gatomic.LoadUint32(aligned)
		if gatomic.CompareAndSwapUint32(aligned, old, (old&^mask)|word) {
			return
		}
	}
}

func GoAnd8(ptr *uint8, val uint8) {
	addr := uintptr(unsafe.Pointer(ptr))
	aligned := (*uint32)(unsafe.Pointer(addr &^ 3))
	shift := (addr & 3) * 8
	mask := ^(uint32(^val) << shift)
	gatomic.AndUint32(aligned, mask)
}

func GoOr8(ptr *uint8, val uint8) {
	addr := uintptr(unsafe.Pointer(ptr))
	aligned := (*uint32)(unsafe.Pointer(addr &^ 3))
	shift := (addr & 3) * 8
	mask := uint32(val) << shift
	gatomic.OrUint32(aligned, mask)
}

func GoStore64(ptr *uint64, val uint64) {
	gatomic.StoreUint64(ptr, val)
}
