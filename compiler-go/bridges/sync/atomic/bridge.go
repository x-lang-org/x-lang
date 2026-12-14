package atomic

import (
	"runtime"
	gatomic "sync/atomic"
	"unsafe"
)

func GoSwapInt32(addr *int32, new int32) int32       { return gatomic.SwapInt32(addr, new) }
func GoSwapUint32(addr *uint32, new uint32) uint32   { return gatomic.SwapUint32(addr, new) }
func GoSwapUintptr(addr *uintptr, new uintptr) uintptr { return gatomic.SwapUintptr(addr, new) }
func GoSwapPointer(addr *unsafe.Pointer, new unsafe.Pointer) unsafe.Pointer {
	return gatomic.SwapPointer(addr, new)
}
func GoSwapInt64(addr *int64, new int64) int64    { return gatomic.SwapInt64(addr, new) }
func GoSwapUint64(addr *uint64, new uint64) uint64 { return gatomic.SwapUint64(addr, new) }

func GoCasInt32(addr *int32, old, new int32) bool       { return gatomic.CompareAndSwapInt32(addr, old, new) }
func GoCasUint32(addr *uint32, old, new uint32) bool   { return gatomic.CompareAndSwapUint32(addr, old, new) }
func GoCasUintptr(addr *uintptr, old, new uintptr) bool { return gatomic.CompareAndSwapUintptr(addr, old, new) }
func GoCasPointer(addr *unsafe.Pointer, old, new unsafe.Pointer) bool {
	return gatomic.CompareAndSwapPointer(addr, old, new)
}
func GoCasInt64(addr *int64, old, new int64) bool    { return gatomic.CompareAndSwapInt64(addr, old, new) }
func GoCasUint64(addr *uint64, old, new uint64) bool { return gatomic.CompareAndSwapUint64(addr, old, new) }

func GoAddInt32(addr *int32, delta int32) int32       { return gatomic.AddInt32(addr, delta) }
func GoAddUint32(addr *uint32, delta uint32) uint32   { return gatomic.AddUint32(addr, delta) }
func GoAddUintptr(addr *uintptr, delta uintptr) uintptr { return gatomic.AddUintptr(addr, delta) }
func GoAddInt64(addr *int64, delta int64) int64       { return gatomic.AddInt64(addr, delta) }
func GoAddUint64(addr *uint64, delta uint64) uint64   { return gatomic.AddUint64(addr, delta) }

func GoAndInt32(addr *int32, mask int32) int32       { return gatomic.AndInt32(addr, mask) }
func GoAndUint32(addr *uint32, mask uint32) uint32   { return gatomic.AndUint32(addr, mask) }
func GoAndUintptr(addr *uintptr, mask uintptr) uintptr { return gatomic.AndUintptr(addr, mask) }
func GoAndInt64(addr *int64, mask int64) int64       { return gatomic.AndInt64(addr, mask) }
func GoAndUint64(addr *uint64, mask uint64) uint64   { return gatomic.AndUint64(addr, mask) }

func GoOrInt32(addr *int32, mask int32) int32       { return gatomic.OrInt32(addr, mask) }
func GoOrUint32(addr *uint32, mask uint32) uint32   { return gatomic.OrUint32(addr, mask) }
func GoOrUintptr(addr *uintptr, mask uintptr) uintptr { return gatomic.OrUintptr(addr, mask) }
func GoOrInt64(addr *int64, mask int64) int64       { return gatomic.OrInt64(addr, mask) }
func GoOrUint64(addr *uint64, mask uint64) uint64   { return gatomic.OrUint64(addr, mask) }

func GoLoadInt32(addr *int32) int32       { return gatomic.LoadInt32(addr) }
func GoLoadUint32(addr *uint32) uint32   { return gatomic.LoadUint32(addr) }
func GoLoadUintptr(addr *uintptr) uintptr { return gatomic.LoadUintptr(addr) }
func GoLoadPointer(addr *unsafe.Pointer) unsafe.Pointer {
	return gatomic.LoadPointer(addr)
}
func GoLoadInt64(addr *int64) int64    { return gatomic.LoadInt64(addr) }
func GoLoadUint64(addr *uint64) uint64 { return gatomic.LoadUint64(addr) }

func GoStoreInt32(addr *int32, val int32)       { gatomic.StoreInt32(addr, val) }
func GoStoreUint32(addr *uint32, val uint32)   { gatomic.StoreUint32(addr, val) }
func GoStoreUintptr(addr *uintptr, val uintptr) { gatomic.StoreUintptr(addr, val) }
func GoStorePointer(addr *unsafe.Pointer, val unsafe.Pointer) {
	gatomic.StorePointer(addr, val)
}
func GoStoreInt64(addr *int64, val int64)    { gatomic.StoreInt64(addr, val) }
func GoStoreUint64(addr *uint64, val uint64) { gatomic.StoreUint64(addr, val) }

func GoProcPin() int {
	runtime.LockOSThread()
	return 0
}

func GoProcUnpin() {
	runtime.UnlockOSThread()
}
