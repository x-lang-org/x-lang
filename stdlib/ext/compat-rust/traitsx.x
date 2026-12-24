// X standard library: standard trait interface declarations (module traitsx)
//
// Each `interface` below names a Rust trait whose behaviour is implemented by
// concrete functions in opsx/rangex/sync3x/ioux/coll2x/str2x/etc.  Marker
// traits are naturally empty interfaces; behavioural traits list their core
// method shape.  X interfaces are structural contracts; the implementing
// helpers live in the modules that own the corresponding data.

module traitsx

interface Add {
    function add(self, other: Self) -> Self,
}

interface AddAssign {
    function add_assign(mutable self, other: Self),
}

interface Sub {
    function sub(self, other: Self) -> Self,
}

interface SubAssign {
    function sub_assign(mutable self, other: Self),
}

interface Mul {
    function mul(self, other: Self) -> Self,
}

interface MulAssign {
    function mul_assign(mutable self, other: Self),
}

interface Div {
    function div(self, other: Self) -> Self,
}

interface DivAssign {
    function div_assign(mutable self, other: Self),
}

interface Rem {
    function rem(self, other: Self) -> Self,
}

interface RemAssign {
    function rem_assign(mutable self, other: Self),
}

interface Neg {
    function neg(self) -> Self,
}

interface Not {
    function not(self) -> Self,
}

interface BitAnd {
    function bitand(self, other: Self) -> Self,
}

interface BitAndAssign {
    function bitand_assign(mutable self, other: Self),
}

interface BitOr {
    function bitor(self, other: Self) -> Self,
}

interface BitOrAssign {
    function bitor_assign(mutable self, other: Self),
}

interface BitXor {
    function bitxor(self, other: Self) -> Self,
}

interface BitXorAssign {
    function bitxor_assign(mutable self, other: Self),
}

interface Shl {
    function shl(self, other: Self) -> Self,
}

interface ShlAssign {
    function shl_assign(mutable self, other: Self),
}

interface Shr {
    function shr(self, other: Self) -> Self,
}

interface ShrAssign {
    function shr_assign(mutable self, other: Self),
}

interface AsyncFn {
    function async_call(self, args: Tuple) -> Self,
}

interface AsyncFnMut {
    function async_call_mut(mutable self, args: Tuple) -> Self,
}

interface AsyncFnOnce {
    function async_call_once(self, args: Tuple) -> Self,
}

interface CoerceUnsized {
}

interface CoerceShared {
}

interface Deref {
    function deref(self) -> Self,
}

interface DerefMut {
    function deref_mut(mutable self) -> Self,
}

interface DerefPure {
}

interface DispatchFromDyn {
}

interface Drop {
    function drop(mutable self),
}

interface Fn {
    function call(self, args: Tuple) -> Self,
}

interface FnMut {
    function call_mut(mutable self, args: Tuple) -> Self,
}

interface FnOnce {
    function call_once(self, args: Tuple) -> Self,
}

interface FromResidual {
    function from_residual(self) -> Self,
}

interface Index {
    function index(self, index: integer) -> Self,
}

interface IndexMut {
    function index_mut(mutable self, index: integer) -> Self,
}

interface IntoBounds {
    function into_bounds(self) -> Self,
}

interface OneSidedRange {
    function bound(self) -> Self,
}

interface RangeBounds {
    function contains(self, item: integer) -> boolean,
}

interface Receiver {
}

interface Residual {
}

interface Try {
    function branch(self) -> Self,
}

interface Yeet {
}

interface Clone {
    function clone(self) -> Self,
}

interface CloneToUninit {
    function clone_to_uninit(self) -> Self,
}

interface Share {
    function share(self) -> Self,
}

interface TrivialClone {
}

interface UseCloned {
}

interface Copy {
}

interface Eq {
}

interface Ord {
    function cmp(self, other: Self) -> integer,
}

interface PartialEq {
    function eq(self, other: Self) -> boolean,
}

interface PartialOrd {
    function partial_cmp(self, other: Self) -> integer,
}

interface Default {
    function default() -> Self,
}

interface Hash {
    function hash(self, state: integer) -> integer,
}

interface Hasher {
    function finish(self) -> integer,
}

interface BuildHasher {
    function build_hasher(self) -> integer,
}

interface Debug {
    function fmt(self, f: integer) -> integer,
}

interface Display {
    function fmt(self, f: integer) -> integer,
}

interface IntoIterator {
    function into_iter(self) -> Self,
}

interface DoubleEndedIterator {
    function next_back(mutable self) -> Self,
}

interface ExactSizeIterator {
    function len(self) -> integer,
}

interface FromIterator {
    function from_iter(iter: integer) -> Self,
}

interface Extend {
    function extend(mutable self, iter: integer),
}

interface FnPtr {
}

interface From {
    function from(value: Self) -> Self,
}

interface Into {
    function into(self) -> Self,
}

interface TryFrom {
    function try_from(value: Self) -> Self,
}

interface TryInto {
    function try_into(self) -> Self,
}

interface AsRef {
    function as_ref(self) -> Self,
}

interface AsMut {
    function as_mut(mutable self) -> Self,
}

interface Borrow {
    function borrow(self) -> Self,
}

interface BorrowMut {
    function borrow_mut(mutable self) -> Self,
}

interface ToOwned {
    function to_owned(self) -> Self,
}

interface Source {
}

interface TryAsDynCompatible {
}

interface Future {
    function poll(self, context: Self) -> Self,
}

interface IntoFuture {
    function into_future(self) -> Self,
}

interface AsyncDrop {
    function drop(self) -> Self,
}

interface Wake {
    function wake(self),
}

interface Termination {
    function report(self) -> integer,
}

interface IsTerminal {
    function is_terminal(self) -> boolean,
}

interface Allocator {
}

interface AllocatorClone {
}

interface GlobalAlloc {
}

interface GlobalAllocator {
}

interface StaticAllocator {
}

interface ZeroablePrimitive {
}

interface Pattern {
    function into_searcher(self) -> Self,
}

interface ReverseSearcher {
}

interface DoubleEndedSearcher {
}

interface Searcher {
}

interface Utf8Pattern {
}

interface VaArgSafe {
}

interface IntoIncoming {
}

interface ToSocketAddrs {
    function to_socket_addrs(self) -> Self,
}

interface Distribution {
}

interface Rng {
}

interface Read {
    function read(mutable self, buf: [integer]) -> integer,
}

interface Write {
    function write(mutable self, buf: [integer]) -> integer,
}

interface Seek {
    function seek(mutable self, pos: integer) -> integer,
}

interface BufRead {
    function fill_buf(mutable self) -> [integer],
}

interface AsFd {
}

interface AsRawFd {
}

interface FromRawFd {
}

interface IntoRawFd {
}

interface AsHandle {
}

interface AsRawHandle {
}

interface FromRawHandle {
}

interface IntoRawHandle {
}

interface AsSocket {
}

interface AsRawSocket {
}

interface FromRawSocket {
}

interface IntoRawSocket {
}

interface Send {
}

interface Sync {
}

interface Sized {
}

interface Unpin {
}

interface Unsize {
}

interface PointeeSized {
}

interface MetaSized {
}

interface Reborrow {
}

interface StructuralPartialEq {
}

interface Tuple {
}

interface Freeze {
}

interface Destruct {
}

interface DiscriminantKind {
}

interface ConstParamTy_ {
}

interface UnsafeUnpin {
}

interface Variance {
}

interface PhantomData {
}

interface PhantomPinned {
}

interface PhantomCovariant {
}

interface PhantomContravariant {
}

interface PhantomInvariant {
}

interface PhantomCovariantLifetime {
}

interface PhantomContravariantLifetime {
}

interface PhantomInvariantLifetime {
}

interface FnPtrMarker {
}

interface Slice {
}

interface Array {
}

interface Concat {
}

interface Join {
}

interface ToString {
}

interface Coroutine {
}
