//! XIR → Erlang emitter (Tier2 backend; dispatch state-machine form).
//!
//! Emits the [`x_xir::structure_region`] dispatch form — valid for every
//! CFG, including irreducible ones — for the same subset the XIR
//! reference executor and the other Tier2 emitters support: scalar
//! ops, direct/indirect (closure) calls, dynamic lists/maps, heap
//! aggregates (`x.rc.alloc`/`set_field`/`field` as shared heap
//! objects), module globals, and print conversions. Erlang is
//! immutable, so the executor's identity model is realized with an
//! ETS heap: every list/map/struct value is `{Tag, Id}` referencing a
//! heap cell, and generated functions thread their SSA slots through
//! an Erlang map with tail-recursive dispatch loops. Semantics
//! (checked 64-bit arithmetic — Erlang integers are bignums, so range
//! checks are explicit — truncating division, index defaults,
//! struct/enum printing) port from the executor into the prelude
//! helpers; traps throw out of the generated `main/0`, which exits 1
//! like the interpreter.
//!
//! The relooper-tree fast path is intentionally not used yet: the
//! dispatch form is always correct. Anything outside the subset is a
//! hard [`EmitError`], never a guess.

use std::collections::{HashMap, HashSet};
use std::fmt;

use x_xir::{
    structure_region, AttrValue, Block, Context, Edge, Module, Operation, StructuredFlow,
    StructuredState, Transition, Type, TypeId, ValueId, DIALECT_CORE, DIALECT_TARGET,
};

/// Why emission failed.
#[derive(Clone, Debug, PartialEq)]
pub enum EmitError {
    /// Region could not be structured.
    Structure(x_xir::StructureError),
    /// Operation outside the emitter subset.
    UnsupportedOp(String),
    /// Call to a callee outside the subset.
    UnsupportedCallee(String),
    /// Wrong operand count for a known operation.
    OperandCount {
        /// Operation name.
        op: String,
        /// Expected operand count.
        expected: usize,
    },
}

impl fmt::Display for EmitError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Structure(error) => write!(f, "cannot structure region: {error}"),
            Self::UnsupportedOp(op) => write!(f, "unsupported operation `{op}`"),
            Self::UnsupportedCallee(name) => write!(f, "unsupported callee `{name}`"),
            Self::OperandCount { op, expected } => {
                write!(f, "`{op}` needs {expected} operand(s)")
            }
        }
    }
}

impl std::error::Error for EmitError {}

impl From<x_xir::StructureError> for EmitError {
    fn from(error: x_xir::StructureError) -> Self {
        Self::Structure(error)
    }
}

type Result<T> = std::result::Result<T, EmitError>;

/// Runtime prelude (top-level functions of the generated `main`
/// module; the emitter prepends the module header and appends
/// globals, the closure dispatcher, generated functions, and
/// `main/0`): the tagged-value identity model over an ETS heap plus
/// helpers porting the reference executor's semantics (coercions,
/// checked arithmetic, compare/index defaults, dynamic collections,
/// aggregate field access, `Display` printing). Traps throw via
/// `xdie`; the generated `main/0` catches and halts 1 like the
/// interpreter's runtime errors.
const PRELUDE: &str = r##"xdie(Msg) ->
    throw({xtrap, Msg}).

xtag({int, _}) -> int;
xtag({float, _}) -> float;
xtag({bool, _}) -> bool;
xtag({str, _}) -> str;
xtag({char, _}) -> char;
xtag({list, _}) -> list;
xtag({map, _}) -> map;
xtag({struct, _}) -> struct;
xtag(unit) -> unit.

xnew_cell(Data) ->
    Id = case get(xcounter) of
        undefined -> 1;
        N -> N + 1
    end,
    put(xcounter, Id),
    ets:insert(xheap, {Id, Data}),
    Id.

xcell(Id) ->
    case ets:lookup(xheap, Id) of
        [{_, Data}] -> Data;
        [] -> xdie(<<"bad heap ref">>)
    end.

xset_cell(Id, Data) ->
    ets:insert(xheap, {Id, Data}),
    unit.

xfill(Fields, Count) ->
    Pad = lists:duplicate(max(0, Count - length(Fields)), unit),
    lists:sublist(Fields ++ Pad, Count).

xint(I) -> {int, I}.
xfloat(F) -> {float, F}.
xbool(B) -> {bool, B}.
xstr(S) -> {str, S}.

xchar(Cp) when Cp < 0 -> {char, 0};
xchar(Cp) when Cp > 16#10FFFF -> {char, 0};
xchar(Cp) when Cp >= 16#D800, Cp =< 16#DFFF -> {char, 0};
xchar(Cp) -> {char, Cp}.

xunit() -> unit.

xlist_new() -> {list, xnew_cell({listheap, []})}.
xmap_new() -> {map, xnew_cell({mapheap, []})}.

xstruct_lit(TypeName, Variants, FieldNames, Fields) ->
    {struct, xnew_cell({structheap, TypeName, Variants, FieldNames, xfill(Fields, length(FieldNames))})}.

xint_checked(I) when I >= -9223372036854775808, I =< 9223372036854775807 -> {int, I};
xint_checked(_) -> xdie(<<"integer overflow">>).

xf2i(F) ->
    case F of
        _ when F /= F -> 0;
        _ when F >= 9.223372036854776e18 -> 9223372036854775807;
        _ when F =< -9.223372036854776e18 -> -9223372036854775808;
        _ -> trunc(F)
    end.

xas_int({int, I}) -> I;
xas_int({float, F}) -> xf2i(F);
xas_int({bool, true}) -> 1;
xas_int({bool, false}) -> 0;
xas_int({char, Cp}) -> Cp;
xas_int(_) -> 0.

xas_float({float, F}) -> F;
xas_float({int, I}) -> I * 1.0;
xas_float({bool, true}) -> 1.0;
xas_float({bool, false}) -> 0.0;
xas_float({char, Cp}) -> Cp * 1.0;
xas_float(_) -> 0.0.

xas_bool({bool, B}) -> B;
xas_bool({int, I}) -> I =/= 0;
xas_bool({float, F}) -> F =/= 0.0;
xas_bool(_) -> false.

xwrap(I, Bits) ->
    Min = -(1 bsl (Bits - 1)),
    Range = 1 bsl Bits,
    Min + ((((I - Min) rem Range) + Range) rem Range).

xnan() -> binary_to_float(<<127, 248, 0, 0, 0, 0, 0, 0>>).
xpinf() -> binary_to_float(<<127, 240, 0, 0, 0, 0, 0, 0>>).
xninf() -> binary_to_float(<<255, 240, 0, 0, 0, 0, 0, 0>>).

xexpand_exp(S) ->
    L = binary_to_list(S),
    case string:split(L, "e") of
        [Mantissa, ExpPart] -> xexpand_parts(Mantissa, ExpPart);
        _ ->
            case string:split(L, "E") of
                [Mantissa, ExpPart] -> xexpand_parts(Mantissa, ExpPart);
                _ -> S
            end
    end.

xexpand_parts(Mantissa, ExpPart) ->
    Exp10 = list_to_integer(ExpPart),
    Digits = [C || C <- Mantissa, C >= $0, C =< $9],
    Neg = lists:member($-, Mantissa),
    Point = Exp10 + 1,
    Out = case Neg of
        true -> "-";
        false -> ""
    end,
    Body = if
        Point >= length(Digits) ->
            Digits ++ lists:duplicate(Point - length(Digits), $0);
        Point =< 0 ->
            "0." ++ lists:duplicate(-Point, $0) ++ Digits;
        true ->
            {Head, Tail} = lists:split(Point, Digits),
            Head ++ "." ++ Tail
    end,
    list_to_binary(Out ++ Body).

xfmt_f64(F) ->
    S = float_to_binary(F, [short]),
    case S of
        <<"nan">> -> <<"NaN">>;
        <<"inf">> -> <<"inf">>;
        <<"-inf">> -> <<"-inf">>;
        _ ->
            case F == trunc(F) of
                true -> iolist_to_binary(io_lib:format("~.1f", [F]));
                false -> xexpand_exp(S)
            end
    end.

xjoin([], _) -> <<>>;
xjoin([One], _) -> xdisplay(<<>>, One);
xjoin([H | T], Sep) -> <<(xdisplay(<<>>, H))/binary, Sep/binary, (xjoin(T, Sep))/binary>>.

xdisplay(Acc, {int, I}) ->
    <<Acc/binary, (integer_to_binary(I))/binary>>;
xdisplay(Acc, {bool, true}) ->
    <<Acc/binary, "true">>;
xdisplay(Acc, {bool, false}) ->
    <<Acc/binary, "false">>;
xdisplay(Acc, {float, F}) ->
    <<Acc/binary, (xfmt_f64(F))/binary>>;
xdisplay(Acc, {str, S}) ->
    <<Acc/binary, S/binary>>;
xdisplay(Acc, {char, Cp}) ->
    <<Acc/binary, Cp/utf8>>;
xdisplay(Acc, unit) ->
    <<Acc/binary, "()">>;
xdisplay(Acc, {list, Id}) ->
    {listheap, Items} = xcell(Id),
    <<Acc/binary, "[", (xjoin(Items, <<", ">>))/binary, "]">>;
xdisplay(Acc, {map, Id}) ->
    {mapheap, Pairs} = xcell(Id),
    Rendered = [[xdisplay(<<>>, K), ": ", xdisplay(<<>>, V)] || {K, V} <- Pairs],
    Flat = xjoin_binaries(Rendered),
    <<Acc/binary, "{", Flat/binary, "}">>;
xdisplay(Acc, {struct, Id}) ->
    {structheap, TN, Vs, FNs, Fs} = xcell(Id),
    case Vs of
        [] ->
            Parts = [[FN, ": ", xdisplay(<<>>, FV)] || {FN, FV} <- lists:zip(FNs, Fs)],
            <<Acc/binary, TN/binary, "{", (xjoin_binaries(Parts))/binary, "}">>;
        _ ->
            TagVal = case Fs of
                [F0 | _] -> xas_int(F0);
                [] -> 0
            end,
            Variant = case TagVal >= 0 andalso TagVal < length(Vs) of
                true -> lists:nth(TagVal + 1, Vs);
                false -> <<"?">>
            end,
            Payloads = case Fs of
                [_ | Rest] -> [P || P <- Rest, P =/= unit];
                [] -> []
            end,
            case Payloads of
                [] -> <<Acc/binary, TN/binary, ".", Variant/binary>>;
                _ -> <<Acc/binary, TN/binary, ".", Variant/binary, "(", (xjoin(Payloads, <<", ">>))/binary, ")">>
            end
    end.

xjoin_binaries([]) -> <<>>;
xjoin_binaries([One]) -> iolist_to_binary(One);
xjoin_binaries([H | T]) -> <<(iolist_to_binary(H))/binary, ", ", (xjoin_binaries(T))/binary>>.

xas_str(V) -> xdisplay(<<>>, V).

xall_eq([], []) -> true;
xall_eq([A | As], [B | Bs]) -> xveq(A, B) andalso xall_eq(As, Bs);
xall_eq(_, _) -> false.

xveq({float, X}, {float, Y}) -> (X == Y) andalso (X == X);
xveq({int, X}, {int, Y}) -> X == Y;
xveq({char, X}, {char, Y}) -> X == Y;
xveq({bool, X}, {bool, Y}) -> X == Y;
xveq({str, X}, {str, Y}) -> X == Y;
xveq(unit, unit) -> true;
xveq({list, A}, {list, B}) ->
    {listheap, LA} = xcell(A),
    {listheap, LB} = xcell(B),
    xall_eq(LA, LB);
xveq({map, A}, {map, B}) ->
    {mapheap, PA} = xcell(A),
    {mapheap, PB} = xcell(B),
    xall_eq([K || {K, _} <- PA], [K || {K, _} <- PB])
        andalso xall_eq([V || {_, V} <- PA], [V || {_, V} <- PB]);
xveq({struct, A}, {struct, B}) ->
    {structheap, TA, VA, FA, XA} = xcell(A),
    {structheap, TB, VB, FB, XB} = xcell(B),
    TA == TB andalso VA == VB andalso FA == FB andalso xall_eq(XA, XB);
xveq(_, _) -> false.

xis_float_pair(A, B) ->
    AOk = xtag(A) == float orelse xtag(A) == int,
    BOk = xtag(B) == float orelse xtag(B) == int,
    AOk andalso BOk andalso (xtag(A) == float orelse xtag(B) == float).

xints({int, X}, {int, Y}) -> {X, Y};
xints(_, _) -> xdie(<<"integer operands expected">>).

xadd(A, B) ->
    case xis_float_pair(A, B) of
        true -> {float, xas_float(A) + xas_float(B)};
        false -> {X, Y} = xints(A, B), xint_checked(X + Y)
    end.

xsub(A, B) ->
    case xis_float_pair(A, B) of
        true -> {float, xas_float(A) - xas_float(B)};
        false -> {X, Y} = xints(A, B), xint_checked(X - Y)
    end.

xmul(A, B) ->
    case xis_float_pair(A, B) of
        true -> {float, xas_float(A) * xas_float(B)};
        false -> {X, Y} = xints(A, B), xint_checked(X * Y)
    end.

xfloat_div(A, B) ->
    case B == 0.0 of
        false -> A / B;
        true ->
            case A == 0.0 orelse A /= A of
                true -> xnan();
                false ->
                    NegZero = (B == 0.0) andalso not (B =:= 0.0),
                    NegResult = (A < 0.0) =/= NegZero,
                    case NegResult of
                        true -> xninf();
                        false -> xpinf()
                    end
            end
    end.

xdiv(A, B) ->
    case xis_float_pair(A, B) of
        true -> {float, xfloat_div(xas_float(A), xas_float(B))};
        false ->
            {X, Y} = xints(A, B),
            if
                Y == 0 -> xdie(<<"division by zero">>);
                X == -9223372036854775808 andalso Y == -1 -> xdie(<<"integer overflow">>);
                true -> {int, X div Y}
            end
    end.

xfloat_rem(A, B) ->
    case B == 0.0 of
        false -> math:fmod(A, B);
        true -> xnan()
    end.

xrem(A, B) ->
    case xis_float_pair(A, B) of
        true -> {float, xfloat_rem(xas_float(A), xas_float(B))};
        false ->
            {X, Y} = xints(A, B),
            if
                Y == 0 -> xdie(<<"division by zero">>);
                X == -9223372036854775808 andalso Y == -1 -> xdie(<<"integer overflow">>);
                true -> {int, X rem Y}
            end
    end.

xbitand(A, B) -> {X, Y} = xints(A, B), {int, X band Y}.
xbitor(A, B) -> {X, Y} = xints(A, B), {int, X bor Y}.
xxor(A, B) -> {X, Y} = xints(A, B), {int, X bxor Y}.

xshl(A, B) ->
    {X, Y} = xints(A, B),
    if
        Y < 0 orelse Y >= 64 -> xdie(<<"shift overflow">>);
        true -> xint_checked(X bsl Y)
    end.

xshr(A, B) ->
    {X, Y} = xints(A, B),
    if
        Y < 0 orelse Y >= 64 -> xdie(<<"shift overflow">>);
        true -> {int, X bsr Y}
    end.

xand({bool, A}, {bool, B}) -> {bool, A andalso B};
xand(_, _) -> xdie(<<"boolean operands expected">>).

xor_op({bool, A}, {bool, B}) -> {bool, A orelse B};
xor_op(_, _) -> xdie(<<"boolean operands expected">>).

xneg({int, I}) -> xint_checked(-I);
xneg({float, F}) -> {float, -F};
xneg(_) -> xdie(<<"integer operand expected">>).

xnot({bool, B}) -> {bool, not B};
xnot(_) -> xdie(<<"boolean operand expected">>).

xbitnot({int, I}) -> {int, I bxor -1};
xbitnot(_) -> xdie(<<"integer operand expected">>).

xabs({int, I}) -> xint_checked(abs(I));
xabs({float, F}) -> {float, abs(F)};
xabs(_) -> xdie(<<"numeric operand expected">>).

xapply_pred(<<"eq">>, Cmp) -> Cmp == 0;
xapply_pred(<<"ne">>, Cmp) -> Cmp =/= 0;
xapply_pred(<<"lt">>, Cmp) -> Cmp < 0;
xapply_pred(<<"le">>, Cmp) -> Cmp =< 0;
xapply_pred(<<"gt">>, Cmp) -> Cmp > 0;
xapply_pred(<<"ge">>, Cmp) -> Cmp >= 0;
xapply_pred(_, _) -> xdie(<<"unsupported comparison predicate">>).

xcmp3(X, Y) when X < Y -> -1;
xcmp3(X, Y) when X > Y -> 1;
xcmp3(_, _) -> 0.

xcps(S) -> unicode:characters_to_list(S).

xstr_cmp(A, B) -> xcmp3(xcps(A), xcps(B)).

xcmp(Pred, A, B) ->
    case xtag(A) =:= xtag(B) of
        false -> xdie(<<"comparison operands must match">>);
        true ->
            case {A, B} of
                {{int, X}, {int, Y}} -> xapply_pred(Pred, xcmp3(X, Y));
                {{char, X}, {char, Y}} -> xapply_pred(Pred, xcmp3(X, Y));
                {{str, X}, {str, Y}} -> xapply_pred(Pred, xstr_cmp(X, Y));
                {{float, X}, {float, Y}} -> xfloat_pred(Pred, X, Y);
                {{bool, X}, {bool, Y}} -> xbool_pred(Pred, X, Y);
                _ -> xdie(<<"comparison operands must match">>)
            end
    end.

xfloat_pred(<<"eq">>, X, Y) -> X == Y;
xfloat_pred(<<"ne">>, X, Y) -> X /= Y;
xfloat_pred(<<"lt">>, X, Y) -> X < Y;
xfloat_pred(<<"le">>, X, Y) -> X =< Y;
xfloat_pred(<<"gt">>, X, Y) -> X > Y;
xfloat_pred(<<"ge">>, X, Y) -> X >= Y;
xfloat_pred(_, _, _) -> xdie(<<"unsupported comparison predicate">>).

xbool_pred(<<"eq">>, X, Y) -> X == Y;
xbool_pred(<<"ne">>, X, Y) -> X /= Y;
xbool_pred(_, _, _) -> xdie(<<"ordering comparison on booleans">>).

xfind_idx(Name, Names) -> xfind_idx(Name, Names, 0).

xfind_idx(_, [], _) -> xdie(<<"unknown field">>);
xfind_idx(Name, [Name | _], Idx) -> Idx;
xfind_idx(Name, [_ | Rest], Idx) -> xfind_idx(Name, Rest, Idx + 1).

xfield({struct, Id}, Name) ->
    {structheap, _, _, FNs, Fs} = xcell(Id),
    lists:nth(xfind_idx(Name, FNs) + 1, Fs);
xfield(_, _) -> xdie(<<"field of non-struct">>).

xset_field({struct, Id}, Name, Val) ->
    {structheap, TN, Vs, FNs, Fs} = xcell(Id),
    Idx = xfind_idx(Name, FNs),
    xset_cell(Id, {structheap, TN, Vs, FNs, xreplace_nth(Idx, Fs, Val)});
xset_field(_, _, _) -> xdie(<<"set_field of non-struct">>).

xreplace_nth(0, [_ | Rest], Val) -> [Val | Rest];
xreplace_nth(N, [H | Rest], Val) -> [H | xreplace_nth(N - 1, Rest, Val)].

xlist_len({list, Id}) ->
    {listheap, Items} = xcell(Id),
    length(Items);
xlist_len({map, Id}) ->
    {mapheap, Pairs} = xcell(Id),
    length(Pairs);
xlist_len(_) -> 0.

xmap_len({map, Id}) ->
    {mapheap, Pairs} = xcell(Id),
    length(Pairs);
xmap_len(_) -> 0.

xlist_get({list, Id}, {int, N}) when N >= 0 ->
    {listheap, Items} = xcell(Id),
    case N < length(Items) of
        true -> lists:nth(N + 1, Items);
        false -> {int, 0}
    end;
xlist_get(_, _) -> {int, 0}.

xlist_push({list, Id}, Item) ->
    {listheap, Items} = xcell(Id),
    xset_cell(Id, {listheap, Items ++ [Item]});
xlist_push(_, _) -> unit.

xpush_int(L, V) -> xlist_push(L, {int, xas_int(V)}).
xpush_double(L, V) -> xlist_push(L, {float, xas_float(V)}).

xpush_str(L, {str, S}) -> xlist_push(L, {str, S});
xpush_str(L, _) -> xlist_push(L, {str, <<>>}).

xmap_put({map, Id}, K, V) ->
    {mapheap, Pairs} = xcell(Id),
    case xmap_find(K, Pairs) of
        not_found -> xset_cell(Id, {mapheap, Pairs ++ [{K, V}]});
        Idx -> xset_cell(Id, {mapheap, xreplace_nth(Idx, Pairs, {K, V})})
    end;
xmap_put(_, _, _) -> unit.

xmap_find(_, []) -> not_found;
xmap_find(K, [{K0, _} | Rest]) ->
    case xveq(K0, K) of
        true -> 0;
        false ->
            case xmap_find(K, Rest) of
                not_found -> not_found;
                Idx -> Idx + 1
            end
    end.

xmap_get({map, Id}, K) ->
    {mapheap, Pairs} = xcell(Id),
    case xmap_find(K, Pairs) of
        not_found -> unit;
        Idx -> element(2, lists:nth(Idx + 1, Pairs))
    end;
xmap_get(_, _) -> unit.

xidx({list, _} = L, I) -> xlist_get(L, I);
xidx({str, S}, {int, N}) when N >= 0 ->
    CPs = xcps(S),
    case N < length(CPs) of
        true -> {char, lists:nth(N + 1, CPs)};
        false -> {str, <<>>}
    end;
xidx({str, _}, {int, _}) -> {str, <<>>};
xidx({map, _} = M, K) -> xmap_get(M, K);
xidx(_, _) -> {int, 0}.

xindex_of({int, I}) -> I;
xindex_of({float, F}) -> xf2i(F);
xindex_of(_) -> xdie(<<"integer indices expected">>).

xsubstr(S, A, B) ->
    Text = case S of
        {str, T} -> T;
        _ -> <<>>
    end,
    Start = xindex_of(A),
    End = xindex_of(B),
    CPs = xcps(Text),
    N = length(CPs),
    case Start < 0 orelse End < 0 orelse Start > End orelse Start > N orelse End > N of
        true -> {str, <<>>};
        false ->
            Slice = lists:sublist(lists:nthtail(Start, CPs), End - Start),
            {str, unicode:characters_to_binary(Slice)}
    end.

xconcat(A, B) -> {str, <<(xas_str(A))/binary, (xas_str(B))/binary>>}.

xstrlen(V) -> length(xcps(xas_str(V))).

xprint(V) ->
    io:format("~ts~n", [xas_str(V)]),
    unit.

xglobal_get(Name) ->
    case get({xglobal, Name}) of
        undefined -> unit;
        V -> V
    end.

xglobal_put(Name, V) ->
    put({xglobal, Name}, V),
    unit.

xexit_byte(I) -> ((I rem 256) + 256) rem 256.

xexit_code({int, I}) -> halt(xexit_byte(I));
xexit_code({float, F}) -> halt(xexit_byte(xf2i(F)));
xexit_code(_) -> halt(0).

"##;

/// A parsed `x.core.struct` declaration: field names/types in layout
/// order plus enum variant names (tag order, empty for class/record).
struct StructDecl {
    field_names: Vec<String>,
    field_types: Vec<Type>,
    variants: Vec<String>,
}

/// Module-level emission scope: defined function names (call checking)
/// plus aggregate declarations (`x.rc.alloc` object construction).
struct EmitScope {
    defined: HashSet<String>,
    decls: HashMap<String, StructDecl>,
}

/// One generated Erlang statement inside a dispatch clause: either a
/// slot-map update (`M2 = M1#{key := Expr}`) or a bare side-effecting
/// expression (print, push, field set, global put).
enum Stmt {
    Assign(String, String),
    Expr(String),
}

/// Emits a whole XIR module as executable Erlang source text (one
/// module `main` holding the runtime prelude over an ETS heap, the
/// generated `xfn_*`/`xloop_*` functions, module globals, and
/// `main/0`).
///
/// Functions with bodies are emitted in definition order; extern ops are
/// skipped (their callees are either special-cased inline or rejected).
/// When a `main` function exists, `main/0` invokes it and propagates
/// an integer result to the process exit code; without one `main/0`
/// does nothing (exit 0). Traps thrown anywhere below `main/0` are
/// caught there and halt 1, matching the interpreter's runtime errors.
///
/// # Errors
///
/// Returns [`EmitError`] for unstructurable regions and operations outside
/// the emitter subset.
pub fn emit_module(context: &mut Context, module: &Module) -> Result<String> {
    // Names with bodies: calls to anything else (externs) must be either
    // special-cased below or rejected here — never emitted as calls to
    // functions that do not exist.
    let defined: HashSet<String> = module
        .ops
        .iter()
        .filter(|op| !op.regions.is_empty())
        .filter_map(|op| attr_symbol(context, op, "sym").map(str::to_string))
        .collect();
    let mut out = String::from(
        "%% generated from XIR by x-codegen-erlang\n-module(main).\n-export([main/0]).\n\n",
    );
    out.push_str(PRELUDE);
    // Module-level mutable globals (`x.core.global` at module scope):
    // stored in the process dictionary under `{xglobal, Name}` and
    // initialized from the literal `init` attribute (or unit when
    // absent) by `xinit_globals`, called from `main/0` before
    // `xfn_main` runs.
    let mut global_inits: Vec<(String, String)> = Vec::new();
    for op in &module.ops {
        let dialect = context.resolve(op.name.dialect).unwrap_or("");
        let name = context.resolve(op.name.op).unwrap_or("");
        if dialect != DIALECT_CORE || name != "global" {
            continue;
        }
        let Some(global) = attr_symbol(context, op, "name") else {
            continue;
        };
        let init = match attr_value(context, op, "init") {
            Some(AttrValue::Integer(number)) => format!("{{int, {number}}}"),
            Some(AttrValue::Bool(flag)) => format!("{{bool, {flag}}}"),
            Some(AttrValue::Float(number)) => format!("{{float, {}}}", float_literal(*number)),
            Some(AttrValue::String(text)) => {
                format!("{{str, {}}}", erlang_string_literal(text))
            }
            Some(AttrValue::Unit) | None => "unit".to_string(),
            Some(_) => {
                return Err(EmitError::UnsupportedOp(
                    "x.core.global (unsupported init)".to_string(),
                ));
            }
        };
        global_inits.push((global.to_string(), init));
    }
    global_inits.sort();
    global_inits.dedup();
    let has_globals = !global_inits.is_empty();
    if has_globals {
        out.push_str("xinit_globals() ->\n");
        let mut lines: Vec<String> = global_inits
            .iter()
            .map(|(name, init)| format!("    xglobal_put({}, {init})", erlang_string_literal(name)))
            .collect();
        lines.push("    unit".to_string());
        out.push_str(&lines.join(",\n"));
        out.push_str(".\n\n");
    }
    // Aggregate declarations (`x.core.struct`) for `x.rc.alloc`.
    let mut decls: HashMap<String, StructDecl> = HashMap::new();
    for op in &module.ops {
        if op.regions.is_empty()
            && context.resolve(op.name.dialect) == Some(DIALECT_CORE)
            && context.resolve(op.name.op) == Some("struct")
        {
            if let (Some(name), Some(decl)) =
                (attr_symbol(context, op, "name"), struct_decl(context, op))
            {
                decls.insert(name.to_string(), decl);
            }
        }
    }
    // Entry-block arity per defined function, for the closure dispatch
    // helper below (Erlang needs a static arity, unlike the Python splat).
    let mut arities: HashMap<String, usize> = HashMap::new();
    for op in &module.ops {
        if let (Some(name), Some(entry)) = (
            attr_symbol(context, op, "sym"),
            op.regions.first().and_then(|region| region.blocks.first()),
        ) {
            arities.insert(name.to_string(), entry.args.len());
        }
    }
    // 闭包分发助手：每个 `__Closure…` 声明对应一个同名提升函数，捕获
    // 字段（`__fn_id` 头字之后的字段）依次传入。声明序不确定 → 按名排序保确定性。
    let mut closure_names: Vec<&String> = decls
        .keys()
        .filter(|name| name.starts_with("__Closure"))
        .collect();
    closure_names.sort();
    if !closure_names.is_empty() {
        out.push_str(
            "xcall(C, Args) ->\n    case C of\n        {struct, Id} ->\n            {structheap, TypeName, _, _, Fields} = xcell(Id),\n            Caps = case Fields of [_ | Rest] -> Rest; [] -> [] end,\n            xcall_dispatch(TypeName, [C] ++ Caps ++ Args);\n        _ -> xdie(<<\"bad closure\">>)\n    end.\n\n",
        );
        out.push_str("xcall_dispatch(TypeName, Full) ->\n");
        let mut clauses: Vec<String> = Vec::new();
        for name in &closure_names {
            let Some(&arity) = arities.get(name.as_str()) else {
                continue;
            };
            let call_args: Vec<String> = (0..arity)
                .map(|i| format!("lists:nth({}, Full)", i + 1))
                .collect();
            clauses.push(format!(
                "    xcall_dispatch({}, Full) -> {}({})",
                erlang_string_literal(name),
                fn_name(name),
                call_args.join(", ")
            ));
        }
        // The generic clause must come last and match by the bound
        // TypeName variable instead of a literal.
        clauses.push("    xcall_dispatch(_, _) -> xdie(<<\"bad closure\">>)".to_string());
        out.push_str(&clauses.join(";\n"));
        out.push_str(".\n\n");
    }
    let scope = EmitScope { defined, decls };
    let has_main = scope.defined.contains("main");
    for op in &module.ops {
        let Some(name) = attr_symbol(context, op, "sym") else {
            continue;
        };
        let name = name.to_string();
        let Some(region) = op.regions.first() else {
            continue; // extern declaration; handled (or rejected) at calls
        };
        let emitted = match structure_region(context, region) {
            Ok(flow) => emit_function(context, &name, region.blocks.as_slice(), &flow, &scope),
            Err(error) => Err(EmitError::Structure(error)),
        };
        match emitted {
            Ok(text) => out.push_str(&text),
            // Without an entry point nothing executes, so an unemittable
            // dead helper (e.g. the Option prelude in an empty program)
            // can be skipped; with `main` every failure stays a hard error.
            // A skipped helper still needs a stub: other emitted helpers
            // may reference it by name (Erlang resolves names statically).
            Err(error) => {
                if has_main {
                    return Err(error);
                }
                let arity = region.blocks.first().map_or(0, |block| block.args.len());
                let params: Vec<String> = (0..arity).map(|i| format!("_a{i}")).collect();
                out.push_str(&format!(
                    "{}({}) -> xdie(<<\"unsupported function `{name}`\">>).\n\n",
                    fn_name(&name),
                    params.join(", ")
                ));
            }
        }
    }
    // Entry point: set up unicode IO and the ETS heap, initialize
    // globals, call `main` when present (traps halt 1), and propagate
    // an integer result to the process exit code.
    let init_call = if has_globals {
        "    xinit_globals(),\n"
    } else {
        ""
    };
    if has_main {
        out.push_str(&format!(
            "main() ->\n    io:setopts(standard_io, [{{encoding, unicode}}]),\n    ets:new(xheap, [named_table, public, set]),\n{init_call}    try xfn_main() of\n        Result -> xexit_code(Result)\n    catch\n        _:_ -> halt(1)\n    end.\n"
        ));
    } else {
        out.push_str(&format!(
            "main() ->\n    io:setopts(standard_io, [{{encoding, unicode}}]),\n    ets:new(xheap, [named_table, public, set]),\n{init_call}    ok.\n"
        ));
    }
    Ok(out)
}

/// [`x_codegen::Backend`] adapter for the Erlang XIR emitter, so the driver
/// registry can select it like any other backend. Legalization is the
/// shared `x_xir` target pass (this emitter needs no `x.target` ops);
/// emission clones the context because structuring allocates slot values.
#[derive(Clone, Copy, Debug, Default)]
pub struct ErlangXirBackend;

impl x_codegen::Backend for ErlangXirBackend {
    type Config = ();

    fn capabilities(&self) -> x_codegen::BackendCapabilities {
        x_codegen::BackendCapabilities {
            tier: x_codegen::Tier::Tier2,
            ..x_codegen::BackendCapabilities::default()
        }
    }

    fn legalize(
        &self,
        context: &mut Context,
        module: &mut Module,
        target: &x_abi::TargetSpec,
    ) -> std::result::Result<(), x_codegen::BackendError> {
        x_xir::legalize_for_target(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        x_xir::select_target_intrinsics(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        x_xir::select_target_casts(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        x_xir::select_target_cmps(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        Ok(())
    }

    fn emit(
        &mut self,
        context: &Context,
        module: &Module,
        out: &mut dyn std::io::Write,
    ) -> std::result::Result<x_codegen::EmitOutput, x_codegen::BackendError> {
        let mut context = context.clone();
        let text =
            emit_module(&mut context, module).map_err(|error| x_codegen::BackendError::Emit {
                message: error.to_string(),
            })?;
        out.write_all(text.as_bytes())
            .map_err(|error| x_codegen::BackendError::io(&error))?;
        Ok(x_codegen::EmitOutput {
            primary: Some(x_codegen::Artifact::source("main.erl", &text)),
            ..x_codegen::EmitOutput::default()
        })
    }

    fn link(
        &self,
        _inputs: &[x_codegen::Artifact],
        _out: &std::path::Path,
        _options: &x_codegen::LinkOptions,
    ) -> std::result::Result<(), x_codegen::BackendError> {
        Err(x_codegen::BackendError::Unsupported {
            feature: "linking (source backend; compile the output with erlc)".to_string(),
        })
    }
}

fn attr_symbol<'c>(context: &'c Context, op: &Operation, key: &str) -> Option<&'c str> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            if let AttrValue::Symbol(sym) = value {
                return context.resolve(*sym);
            }
        }
    }
    None
}

fn attr_value<'c>(context: &Context, op: &'c Operation, key: &str) -> Option<&'c AttrValue> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            return Some(value);
        }
    }
    None
}

/// Resolves a type-valued attribute by (uninterned) key name.
fn attr_type_id(context: &Context, op: &Operation, key: &str) -> Option<TypeId> {
    match attr_value(context, op, key) {
        Some(AttrValue::Type(type_id)) => Some(*type_id),
        _ => None,
    }
}

/// Resolves a string-array attribute by (uninterned) key name (empty
/// when absent).
fn attr_string_array(context: &Context, op: &Operation, key: &str) -> Vec<String> {
    match attr_value(context, op, key) {
        Some(AttrValue::StringArray(items)) => items.clone(),
        _ => Vec::new(),
    }
}

/// The aggregate name behind a `*struct T` (or bare `struct T`) type id.
fn struct_type_name(context: &Context, type_id: TypeId) -> Option<String> {
    let ty = context.types.get(type_id)?;
    let ty = match ty {
        Type::Pointer(inner) => context.types.get(*inner)?,
        other => other,
    };
    match ty {
        Type::Struct { name, .. } => context.resolve(*name).map(ToString::to_string),
        _ => None,
    }
}

/// Parses one `x.core.struct` declaration op.
fn struct_decl(context: &Context, op: &Operation) -> Option<StructDecl> {
    let fields_id = attr_type_id(context, op, "fields")?;
    let Type::Tuple(field_ids) = context.types.get(fields_id)?.clone() else {
        return None;
    };
    let field_types: Vec<Type> = field_ids
        .iter()
        .filter_map(|id| context.types.get(*id).cloned())
        .collect();
    Some(StructDecl {
        field_names: attr_string_array(context, op, "field_names"),
        field_types,
        variants: attr_string_array(context, op, "variants"),
    })
}

fn slot_name(slot: ValueId) -> String {
    format!("s{}", slot.raw())
}

fn value_name(value: ValueId) -> String {
    format!("v{}", value.raw())
}

fn sanitize(name: &str) -> String {
    let mut out = String::new();
    for ch in name.chars() {
        if ch.is_ascii_alphanumeric() || ch == '_' {
            out.push(ch);
        } else {
            out.push('_');
        }
    }
    out
}

/// Erlang function name for a user function: `xfn_` prefix keeps names
/// clear of prelude helpers (Erlang function names cannot start with
/// `_`, so the prefix does double duty).
fn fn_name(name: &str) -> String {
    format!("xfn_{}", sanitize(name))
}

/// Tail-recursive dispatch-loop function for a user function.
fn loop_name(name: &str) -> String {
    format!("xloop_{}", sanitize(name))
}

/// Zero-value literal for an aggregate field type at `x.rc.alloc`,
/// recursing into nested aggregates like the executor's `zero_value`
/// (depth-bounded so recursive pointer fields terminate in unit).
fn zero_expr(
    context: &Context,
    decls: &HashMap<String, StructDecl>,
    ty: &Type,
    depth: u32,
) -> String {
    match ty {
        Type::Int(_) => "{int, 0}".to_string(),
        Type::Float(_) => "{float, 0.0}".to_string(),
        Type::Bool => "{bool, false}".to_string(),
        Type::Opaque(symbol) if context.resolve(*symbol) == Some("string") => {
            "{str, <<>>}".to_string()
        }
        Type::Pointer(inner) if depth < 4 => context.types.get(*inner).map_or_else(
            || "unit".to_string(),
            |inner_ty| zero_expr(context, decls, inner_ty, depth + 1),
        ),
        Type::Struct { name, .. } if depth < 4 => {
            let name = context.resolve(*name).unwrap_or("");
            if decls.contains_key(name) {
                struct_literal(context, decls, name, depth + 1)
            } else {
                "unit".to_string()
            }
        }
        _ => "unit".to_string(),
    }
}

/// `xstruct_lit(…)` construction for a declared aggregate with
/// zero-initialized fields (see [`zero_expr`]).
fn struct_literal(
    context: &Context,
    decls: &HashMap<String, StructDecl>,
    type_name: &str,
    depth: u32,
) -> String {
    let Some(decl) = decls.get(type_name) else {
        return "unit".to_string();
    };
    let variants: Vec<String> = decl
        .variants
        .iter()
        .map(|v| erlang_string_literal(v))
        .collect();
    let field_names: Vec<String> = decl
        .field_names
        .iter()
        .map(|f| erlang_string_literal(f))
        .collect();
    let fields: Vec<String> = decl
        .field_types
        .iter()
        .map(|field_ty| zero_expr(context, decls, field_ty, depth))
        .collect();
    format!(
        "xstruct_lit({}, [{}], [{}], [{}])",
        erlang_string_literal(type_name),
        variants.join(", "),
        field_names.join(", "),
        fields.join(", ")
    )
}

/// Reads a value from the slot map currently bound to `cur`, through
/// to the process-dictionary global when the value is a global ref.
fn expr_of(
    cur: &str,
    value: ValueId,
    arg_slots: &HashMap<ValueId, String>,
    global_names: &HashMap<ValueId, String>,
) -> String {
    if let Some(name) = global_names.get(&value) {
        return format!("xglobal_get({})", erlang_string_literal(name));
    }
    let key = arg_slots
        .get(&value)
        .cloned()
        .unwrap_or_else(|| value_name(value));
    format!("maps:get({key}, {cur}, unit)")
}

fn emit_function(
    context: &Context,
    name: &str,
    blocks: &[Block],
    flow: &StructuredFlow,
    scope: &EmitScope,
) -> Result<String> {
    let mut arg_slots: HashMap<ValueId, String> = HashMap::new();
    for (block, state) in blocks.iter().zip(flow.states.iter()) {
        for (&arg, slot) in block.args.iter().zip(state.args.iter()) {
            arg_slots.insert(arg, slot_name(*slot));
        }
    }
    // `x.core.global` results read through to the process dictionary.
    let mut global_names: HashMap<ValueId, String> = HashMap::new();
    for block in blocks {
        for op in &block.ops {
            let dialect = context.resolve(op.name.dialect).unwrap_or("");
            let op_name = context.resolve(op.name.op).unwrap_or("");
            if dialect == DIALECT_CORE && op_name == "global" {
                if let (Some(result), Some(global)) =
                    (op.results.first(), attr_symbol(context, op, "name"))
                {
                    global_names.insert(*result, global.to_string());
                }
            }
        }
    }

    // Entry: build the initial slot map (params bound, everything
    // else unit) and tail-call the dispatch loop at state 0.
    let param_slots: HashMap<String, String> = flow
        .params
        .iter()
        .enumerate()
        .map(|(index, slot)| (slot_name(*slot), format!("_a{index}")))
        .collect();
    let mut declared: Vec<String> = Vec::new();
    for slot in flow.states.iter().flat_map(|state| state.args.iter()) {
        declared.push(slot_name(*slot));
    }
    for block in blocks {
        for op in &block.ops {
            for result in &op.results {
                declared.push(value_name(*result));
            }
        }
    }
    declared.sort();
    declared.dedup();
    let entries: Vec<String> = declared
        .iter()
        .map(|var| match param_slots.get(var) {
            Some(param) => format!("{var} => {param}"),
            None => format!("{var} => unit"),
        })
        .collect();
    let params: Vec<String> = (0..flow.params.len())
        .map(|index| format!("_a{index}"))
        .collect();

    let mut out = String::new();
    out.push_str(&format!(
        "{}({}) ->\n    {}(0, #{{{}}}).\n\n",
        fn_name(name),
        params.join(", "),
        loop_name(name),
        entries.join(", ")
    ));

    // Dispatch loop: one clause per block, threading the slot map
    // through sequentially renamed variables M0, M1, ...; the clause
    // ends in a tail call to the successor state (or a return value).
    let loop_fn = loop_name(name);
    for (index, state) in flow.states.iter().enumerate() {
        let mut lines: Vec<String> = Vec::new();
        let mut cur = "M0".to_string();
        for op in &blocks[index].ops {
            match emit_op(context, op, &cur, &arg_slots, &global_names, scope)? {
                None => {}
                Some(Stmt::Expr(text)) => lines.push(format!("    {text}")),
                Some(Stmt::Assign(key, text)) => {
                    let next_var = fresh_map_var(&cur);
                    lines.push(format!("    {next_var} = {cur}#{{{key} := {text}}}"));
                    cur = next_var;
                }
            }
        }
        lines.push(format!(
            "    {}",
            emit_transition(state, &loop_fn, &cur, &arg_slots, &global_names, 4)
        ));
        // 所有 state 子句以 `;` 结束，函数最后由兜底子句以 `.` 收尾：
        // 若最后一个 state 子句用 `.`，兜底子句会被视为同名函数重复定义。
        out.push_str(&format!(
            "{}({}, M0) ->\n{};\n",
            loop_fn,
            index,
            lines.join(",\n")
        ));
    }
    out.push_str(&format!(
        "{}(_, _) -> xdie(<<\"bad state\">>).\n\n",
        loop_fn
    ));
    Ok(out)
}

/// Next map-threading variable after `M<n>` (`M0` → `M1`, …). Branch
/// clauses reuse the same names locally (Erlang case clauses have
/// their own scope), so a purely textual counter is sufficient.
fn fresh_map_var(cur: &str) -> String {
    let n: usize = cur.trim_start_matches('M').parse().unwrap_or(0);
    format!("M{}", n + 1)
}

/// Edge assignments from `cur`: evaluates every RHS into a temp first
/// (parallel phi semantics), then applies one map update. Returns the
/// emitted lines (without trailing commas) and the final map variable.
fn edge_lines(
    edge: &Edge,
    cur: &str,
    arg_slots: &HashMap<ValueId, String>,
    global_names: &HashMap<ValueId, String>,
    indent: &str,
) -> (Vec<String>, String) {
    let mut lines: Vec<String> = Vec::new();
    let mut temps: Vec<String> = Vec::new();
    for (index, assignment) in edge.assignments.iter().enumerate() {
        let temp = format!("Tmp{index}");
        lines.push(format!(
            "{indent}{temp} = {}",
            expr_of(cur, assignment.value, arg_slots, global_names)
        ));
        temps.push(format!("{} := {temp}", slot_name(assignment.slot)));
    }
    if temps.is_empty() {
        (lines, cur.to_string())
    } else {
        let next = fresh_map_var(cur);
        lines.push(format!("{indent}{next} = {cur}#{{{}}}", temps.join(", ")));
        (lines, next)
    }
}

fn emit_transition(
    state: &StructuredState,
    loop_fn: &str,
    cur: &str,
    arg_slots: &HashMap<ValueId, String>,
    global_names: &HashMap<ValueId, String>,
    indent: usize,
) -> String {
    let pad = " ".repeat(indent);
    let branch = |edge: &Edge, out_lines: &mut Vec<String>| -> String {
        let (mut lines, final_var) = edge_lines(edge, cur, arg_slots, global_names, &pad);
        lines.push(format!(
            "{pad}{loop_fn}({}, {final_var})",
            edge.target.index()
        ));
        out_lines.extend(lines);
        String::new()
    };
    match &state.transition {
        Transition::Goto(edge) => {
            let (mut lines, final_var) = edge_lines(edge, cur, arg_slots, global_names, &pad);
            lines.push(format!(
                "{pad}{loop_fn}({}, {final_var})",
                edge.target.index()
            ));
            lines.join(",\n")
        }
        Transition::CondBranch {
            condition,
            then_edge,
            else_edge,
        } => {
            let mut then_lines: Vec<String> = Vec::new();
            branch(then_edge, &mut then_lines);
            let mut else_lines: Vec<String> = Vec::new();
            branch(else_edge, &mut else_lines);
            // Branch bodies reuse the same temp/map names: Erlang case
            // clauses are separate scopes, so reuse is sound. The
            // closure above already rendered with the base indent;
            // reindent nested lines by one level.
            let reindent = |lines: &[String]| -> String {
                lines
                    .iter()
                    .map(|line| format!("    {line}"))
                    .collect::<Vec<_>>()
                    .join(",\n")
            };
            format!(
                "case xas_bool({}) of\n{pad}    true ->\n{};\n{pad}    false ->\n{}\n{pad}end",
                expr_of(cur, *condition, arg_slots, global_names),
                reindent(&then_lines),
                reindent(&else_lines)
            )
        }
        Transition::Switch {
            value,
            cases,
            default,
        } => {
            let mut arms: Vec<String> = Vec::new();
            for (label, edge) in cases {
                let (mut lines, final_var) =
                    edge_lines(edge, cur, arg_slots, global_names, &format!("{pad}    "));
                lines.push(format!(
                    "{pad}    {loop_fn}({}, {final_var})",
                    edge.target.index()
                ));
                arms.push(format!("{pad}    {label} ->\n{}", lines.join(",\n")));
            }
            let (mut lines, final_var) =
                edge_lines(default, cur, arg_slots, global_names, &format!("{pad}    "));
            lines.push(format!(
                "{pad}    {loop_fn}({}, {final_var})",
                default.target.index()
            ));
            arms.push(format!("{pad}    _ ->\n{}", lines.join(",\n")));
            format!(
                "case xas_int({}) of\n{}\n{pad}end",
                expr_of(cur, *value, arg_slots, global_names),
                arms.join(";\n")
            )
        }
        Transition::Return { value } => match value {
            Some(value) => expr_of(cur, *value, arg_slots, global_names),
            None => "unit".to_string(),
        },
        Transition::Unreachable => "xdie(<<\"unreachable\">>)".to_string(),
    }
}

fn operands(
    op: &Operation,
    expected: usize,
    cur: &str,
    arg_slots: &HashMap<ValueId, String>,
    global_names: &HashMap<ValueId, String>,
) -> Result<Vec<String>> {
    if op.operands.len() != expected {
        return Err(EmitError::OperandCount {
            op: "operation".to_string(),
            expected,
        });
    }
    Ok(op
        .operands
        .iter()
        .map(|&value| expr_of(cur, value, arg_slots, global_names))
        .collect())
}

fn wrap_assign(result: Option<ValueId>, text: String) -> Stmt {
    match result {
        Some(result) => Stmt::Assign(value_name(result), text),
        None => Stmt::Expr(text),
    }
}

fn emit_op(
    context: &Context,
    op: &Operation,
    cur: &str,
    arg_slots: &HashMap<ValueId, String>,
    global_names: &HashMap<ValueId, String>,
    scope: &EmitScope,
) -> Result<Option<Stmt>> {
    let dialect = context.resolve(op.name.dialect).unwrap_or("");
    let name = context.resolve(op.name.op).unwrap_or("");
    if dialect == "x.mir" && name == "drop" {
        return Ok(None);
    }
    if dialect == "x.mir" && name == "dup" {
        // Perceus dup: values are shared heap references already.
        if let (Some(result), Some(&source)) = (op.results.first(), op.operands.first()) {
            return Ok(Some(Stmt::Assign(
                value_name(*result),
                expr_of(cur, source, arg_slots, global_names),
            )));
        }
        return Ok(None);
    }
    if dialect == "x.rc" && name == "alloc" {
        let result = op
            .results
            .first()
            .ok_or_else(|| EmitError::UnsupportedOp("x.rc.alloc (missing result)".to_string()))?;
        let type_id = attr_type_id(context, op, "type")
            .ok_or_else(|| EmitError::UnsupportedOp("x.rc.alloc (missing type)".to_string()))?;
        let type_name = struct_type_name(context, type_id).ok_or_else(|| {
            EmitError::UnsupportedOp("x.rc.alloc (not a struct type)".to_string())
        })?;
        if !scope.decls.contains_key(&type_name) {
            return Err(EmitError::UnsupportedOp(format!(
                "x.rc.alloc (undeclared struct `{type_name}`)"
            )));
        }
        return Ok(Some(Stmt::Assign(
            value_name(*result),
            struct_literal(context, &scope.decls, &type_name, 0),
        )));
    }
    // Global references materialize nothing: reads go through
    // `xglobal_get` and stores through `xglobal_put` directly.
    if dialect == DIALECT_CORE && name == "global" {
        return Ok(None);
    }
    // Legalized `x.target.<arch>.<intrinsic>` ops reuse the intrinsic arms.
    let is_target = dialect == DIALECT_TARGET;
    let name = if is_target {
        name.rsplit('.').next().unwrap_or(name)
    } else {
        name
    };
    if !is_target && dialect != DIALECT_CORE {
        return Err(EmitError::UnsupportedOp(format!("{dialect}.{name}")));
    }
    let result = op.results.first().copied();
    let stmt: Stmt = match name {
        "const" => {
            let literal = match attr_value(context, op, "value") {
                Some(AttrValue::Integer(number)) => format!("{{int, {number}}}"),
                Some(AttrValue::Bool(flag)) => format!("{{bool, {flag}}}"),
                Some(AttrValue::Float(number)) => format!("{{float, {}}}", float_literal(*number)),
                Some(AttrValue::String(text)) => {
                    format!("{{str, {}}}", erlang_string_literal(text))
                }
                Some(AttrValue::Unit) => "unit".to_string(),
                _ => {
                    return Err(EmitError::UnsupportedOp(
                        "x.core.const (unsupported value)".to_string(),
                    ));
                }
            };
            wrap_assign(result, literal)
        }
        "assign" => {
            let args = operands(op, 1, cur, arg_slots, global_names)?;
            wrap_assign(result, args[0].clone())
        }
        "store" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            let Some(global) = op
                .operands
                .first()
                .and_then(|value| global_names.get(value))
            else {
                return Err(EmitError::UnsupportedOp(
                    "x.core.store (non-global target)".to_string(),
                ));
            };
            Stmt::Expr(format!(
                "xglobal_put({}, {})",
                erlang_string_literal(global),
                args[1]
            ))
        }
        "set_field" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.set_field (missing field)".to_string())
            })?;
            Stmt::Expr(format!(
                "xset_field({}, {}, {})",
                args[0],
                erlang_string_literal(field),
                args[1]
            ))
        }
        "field" => {
            let args = operands(op, 1, cur, arg_slots, global_names)?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.field (missing field)".to_string())
            })?;
            wrap_assign(
                result,
                format!("xfield({}, {})", args[0], erlang_string_literal(field)),
            )
        }
        "add" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xadd({}, {})", args[0], args[1]))
        }
        "sub" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xsub({}, {})", args[0], args[1]))
        }
        "mul" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xmul({}, {})", args[0], args[1]))
        }
        "div" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xdiv({}, {})", args[0], args[1]))
        }
        "rem" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xrem({}, {})", args[0], args[1]))
        }
        "bitand" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xbitand({}, {})", args[0], args[1]))
        }
        "bitor" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xbitor({}, {})", args[0], args[1]))
        }
        "xor" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xxor({}, {})", args[0], args[1]))
        }
        "shl" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xshl({}, {})", args[0], args[1]))
        }
        "shr" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xshr({}, {})", args[0], args[1]))
        }
        "and" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xand({}, {})", args[0], args[1]))
        }
        "or" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xor_op({}, {})", args[0], args[1]))
        }
        "cmp" => {
            let args = operands(op, 2, cur, arg_slots, global_names)?;
            let predicate = attr_symbol(context, op, "predicate").unwrap_or("eq");
            match predicate {
                "eq" | "ne" | "lt" | "le" | "gt" | "ge" => wrap_assign(
                    result,
                    format!(
                        "{{bool, xcmp({}, {}, {})}}",
                        erlang_string_literal(predicate),
                        args[0],
                        args[1]
                    ),
                ),
                other => {
                    return Err(EmitError::UnsupportedOp(format!("x.core.cmp {other}")));
                }
            }
        }
        "neg" => {
            let args = operands(op, 1, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xneg({})", args[0]))
        }
        "not" => {
            let args = operands(op, 1, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xnot({})", args[0]))
        }
        "bitnot" => {
            let args = operands(op, 1, cur, arg_slots, global_names)?;
            wrap_assign(result, format!("xbitnot({})", args[0]))
        }
        "sqrt" | "floor" | "ceil" | "fabs" | "pow" | "abs" if is_target => {
            let count = if name == "pow" { 2 } else { 1 };
            let args = operands(op, count, cur, arg_slots, global_names)?;
            let call = match name {
                "fabs" => format!("{{float, abs(xas_float({}))}}", args[0]),
                "sqrt" => format!("{{float, math:sqrt(xas_float({}))}}", args[0]),
                "floor" => format!("{{float, math:floor(xas_float({}))}}", args[0]),
                "ceil" => format!("{{float, math:ceil(xas_float({}))}}", args[0]),
                "pow" => format!(
                    "{{float, math:pow(xas_float({}), xas_float({}))}}",
                    args[0], args[1]
                ),
                _ => format!("xabs({})", args[0]),
            };
            wrap_assign(result, call)
        }
        "cast" | "trunc8" | "trunc16" | "trunc32" => {
            // `trunc*` is the selected form of cast (legalize::select_target_casts);
            // it keeps the `to` attribute, so this body applies as-is.
            if name != "cast" && !is_target {
                return Err(EmitError::UnsupportedOp(format!("x.core.{name}")));
            }
            let args = operands(op, 1, cur, arg_slots, global_names)?;
            let unsupported = |what: &str| EmitError::UnsupportedOp(format!("x.core.cast {what}"));
            let text = match attr_value(context, op, "to") {
                Some(AttrValue::Type(type_id)) => match context.types.get(*type_id) {
                    Some(x_xir::Type::Int(8)) => {
                        format!("{{int, xwrap(xas_int({}), 8)}}", args[0])
                    }
                    Some(x_xir::Type::Int(16)) => {
                        format!("{{int, xwrap(xas_int({}), 16)}}", args[0])
                    }
                    Some(x_xir::Type::Int(32)) => {
                        format!("{{int, xwrap(xas_int({}), 32)}}", args[0])
                    }
                    Some(x_xir::Type::Int(_)) => format!("{{int, xas_int({})}}", args[0]),
                    Some(x_xir::Type::Float(_)) => format!("{{float, xas_float({})}}", args[0]),
                    Some(x_xir::Type::Bool) => format!("{{bool, xas_bool({})}}", args[0]),
                    Some(x_xir::Type::Opaque(sym)) if context.resolve(*sym) == Some("string") => {
                        format!("{{str, xas_str({})}}", args[0])
                    }
                    _ => return Err(unsupported("(unsupported target type)")),
                },
                _ => return Err(unsupported("(missing target type)")),
            };
            wrap_assign(result, text)
        }
        "call" => emit_call(context, op, cur, arg_slots, global_names, result, scope)?,
        other => return Err(EmitError::UnsupportedOp(format!("x.core.{other}"))),
    };
    Ok(Some(stmt))
}

fn emit_call(
    context: &Context,
    op: &Operation,
    cur: &str,
    arg_slots: &HashMap<ValueId, String>,
    global_names: &HashMap<ValueId, String>,
    result: Option<ValueId>,
    scope: &EmitScope,
) -> Result<Stmt> {
    let Some(callee) = attr_symbol(context, op, "callee") else {
        // 间接调用：首操作数是闭包对象（`__Closure…`），`xcall` 按类型
        // 名分发到同名提升函数并传入捕获字段。
        let (callee_value, rest) = op.operands.split_first().ok_or(EmitError::OperandCount {
            op: "x.core.call (indirect)".to_string(),
            expected: 1,
        })?;
        let rest: Vec<String> = rest
            .iter()
            .map(|&v| expr_of(cur, v, arg_slots, global_names))
            .collect();
        let text = format!(
            "xcall({}, [{}])",
            expr_of(cur, *callee_value, arg_slots, global_names),
            rest.join(", ")
        );
        return Ok(wrap_assign(result, text));
    };
    let callee = callee.to_string();
    let args: Vec<String> = op
        .operands
        .iter()
        .map(|&value| expr_of(cur, value, arg_slots, global_names))
        .collect();
    let joined = args.join(", ");
    let arg_or = |index: usize| -> String {
        args.get(index)
            .cloned()
            .unwrap_or_else(|| "unit".to_string())
    };
    Ok(match callee.as_str() {
        "x_from_str" | "x_from_int" | "x_from_bool" | "x_from_float" | "x_from_double"
        | "x_from_ptr" | "x_from_ptr_owned" | "x_as_ptr" => wrap_assign(result, arg_or(0)),
        "x_print" => Stmt::Expr(format!("xprint({})", arg_or(0))),
        "puts" => Stmt::Expr(format!("xprint({})", arg_or(0))),
        "x_str_concat" => wrap_assign(result, format!("xconcat({}, {})", arg_or(0), arg_or(1))),
        "strlen" => wrap_assign(result, format!("{{int, xstrlen({})}}", arg_or(0))),
        "sqrt" => wrap_assign(
            result,
            format!("{{float, math:sqrt(xas_float({}))}}", arg_or(0)),
        ),
        "floor" => wrap_assign(
            result,
            format!("{{float, math:floor(xas_float({}))}}", arg_or(0)),
        ),
        "ceil" => wrap_assign(
            result,
            format!("{{float, math:ceil(xas_float({}))}}", arg_or(0)),
        ),
        "fabs" => wrap_assign(result, format!("{{float, abs(xas_float({}))}}", arg_or(0))),
        "pow" => {
            let a = arg_or(0);
            let b = arg_or(1);
            wrap_assign(
                result,
                format!("{{float, math:pow(xas_float({a}), xas_float({b}))}}"),
            )
        }
        "abs" => wrap_assign(result, format!("xabs({})", arg_or(0))),
        "x_substring" => wrap_assign(
            result,
            format!("xsubstr({}, {}, {})", arg_or(0), arg_or(1), arg_or(2)),
        ),
        // Dynamic lists are shared ETS heap cells (identity model); the
        // `x_list_new_kind` element kind is a C-runtime storage hint.
        "x_list_new" | "x_list_new_kind" => wrap_assign(result, "xlist_new()".to_string()),
        "x_list_push" | "x_list_push_int" | "x_list_push_double" | "x_list_push_str" => {
            let list = arg_or(0);
            let item = arg_or(1);
            let text = match callee.as_str() {
                "x_list_push_int" => format!("xpush_int({list}, {item})"),
                "x_list_push_double" => format!("xpush_double({list}, {item})"),
                "x_list_push_str" => format!("xpush_str({list}, {item})"),
                _ => format!("xlist_push({list}, {item})"),
            };
            Stmt::Expr(text)
        }
        "x_list_len" => wrap_assign(result, format!("{{int, xlist_len({})}}", arg_or(0))),
        "x_list_get" => wrap_assign(result, format!("xlist_get({}, {})", arg_or(0), arg_or(1))),
        "__index__" => wrap_assign(result, format!("xidx({}, {})", arg_or(0), arg_or(1))),
        "x_map_new" => wrap_assign(result, "xmap_new()".to_string()),
        "x_map_put" => Stmt::Expr(format!(
            "xmap_put({}, {}, {})",
            arg_or(0),
            arg_or(1),
            arg_or(2)
        )),
        "x_map_get" => wrap_assign(result, format!("xmap_get({}, {})", arg_or(0), arg_or(1))),
        "x_map_len" => wrap_assign(result, format!("{{int, xmap_len({})}}", arg_or(0))),
        "x_as_int" => wrap_assign(result, format!("{{int, xas_int({})}}", arg_or(0))),
        "x_as_float" | "x_as_double" => {
            wrap_assign(result, format!("{{float, xas_float({})}}", arg_or(0)))
        }
        "x_as_bool" => wrap_assign(result, format!("{{bool, xas_bool({})}}", arg_or(0))),
        "x_as_str" | "x_to_str" => wrap_assign(result, format!("{{str, xas_str({})}}", arg_or(0))),
        "x_from_char" => wrap_assign(result, format!("xchar(xas_int({}))", arg_or(0))),
        _ if scope.defined.contains(callee.as_str()) => {
            wrap_assign(result, format!("{}({joined})", fn_name(&callee)))
        }
        _ => {
            return Err(EmitError::UnsupportedCallee(callee));
        }
    })
}

/// Erlang binary literal for `text` (`<<"…">>`; control characters
/// escaped as `\x{XX}`, everything else — including non-ASCII — passed
/// through; erlc reads sources as UTF-8).
fn erlang_string_literal(text: &str) -> String {
    let mut out = String::from("<<\"");
    for ch in text.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\x{{{:x}}}", c as u32)),
            c => out.push(c),
        }
    }
    out.push_str("\">>");
    out
}

fn float_literal(number: f64) -> String {
    if number.is_nan() {
        "xnan()".to_string()
    } else if number.is_infinite() {
        if number > 0.0 {
            "xpinf()".to_string()
        } else {
            "xninf()".to_string()
        }
    } else {
        format!("{number:?}")
    }
}

#[cfg(test)]
mod tests {
    use x_mir::{
        MirBinOp, MirType, SsaBlock, SsaFunction, SsaInstruction, SsaOperand, SsaPhi,
        SsaTerminator, SsaValue, SsaValueKind,
    };
    use x_xir::lower_ssa_function;

    use super::*;

    fn int_value(block: usize, kind: SsaValueKind) -> SsaValue {
        SsaValue {
            ty: MirType::Int(64),
            block,
            kind,
        }
    }

    fn diamond_ssa() -> SsaFunction {
        SsaFunction {
            name: "pick".to_string(),
            parameters: vec![0, 1],
            parameter_types: vec![MirType::Int(64), MirType::Int(64)],
            return_type: MirType::Int(64),
            blocks: vec![
                SsaBlock {
                    id: 0,
                    predecessors: Vec::new(),
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::BinaryOp {
                        dest: 2,
                        op: MirBinOp::Eq,
                        left: SsaOperand::Value(0),
                        right: SsaOperand::Value(1),
                    }],
                    terminator: SsaTerminator::CondBranch {
                        cond: SsaOperand::Value(2),
                        then_block: 1,
                        else_block: 2,
                    },
                },
                SsaBlock {
                    id: 1,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 3,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(10)),
                    }],
                    terminator: SsaTerminator::Branch { target: 3 },
                },
                SsaBlock {
                    id: 2,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 4,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(20)),
                    }],
                    terminator: SsaTerminator::Branch { target: 3 },
                },
                SsaBlock {
                    id: 3,
                    predecessors: vec![1, 2],
                    phis: vec![SsaPhi {
                        dest: 5,
                        local: 0,
                        ty: MirType::Int(64),
                        incoming: vec![(1, 3), (2, 4)],
                    }],
                    instructions: Vec::new(),
                    terminator: SsaTerminator::Return {
                        value: Some(SsaOperand::Value(5)),
                    },
                },
            ],
            values: vec![
                int_value(0, SsaValueKind::Parameter(0)),
                int_value(0, SsaValueKind::Parameter(1)),
                SsaValue {
                    ty: MirType::Bool,
                    block: 0,
                    kind: SsaValueKind::Instruction,
                },
                int_value(1, SsaValueKind::Instruction),
                int_value(2, SsaValueKind::Instruction),
                int_value(3, SsaValueKind::Phi),
            ],
        }
    }

    fn run_with_erlc(source: &str, tag: &str) -> Option<std::process::Output> {
        // Spawn failure (no erlc on PATH) is the unavailable signal;
        // `-version` output/status varies across OTP releases.
        std::process::Command::new("erlc")
            .arg("-version")
            .output()
            .ok()?;
        let dir =
            std::env::temp_dir().join(format!("x-xir-erlang-test-{}-{tag}", std::process::id()));
        std::fs::create_dir_all(&dir).ok()?;
        let src_path = dir.join("main.erl");
        std::fs::write(&src_path, source).ok()?;
        let compiled = std::process::Command::new("erlc")
            .arg("-o")
            .arg(&dir)
            .arg(&src_path)
            .output()
            .ok();
        let compiled = compiled?;
        if !compiled.status.success() {
            let _ = std::fs::remove_dir_all(&dir);
            panic!(
                "erlc failed: {}\n{}",
                String::from_utf8_lossy(&compiled.stdout),
                String::from_utf8_lossy(&compiled.stderr)
            );
        }
        let output = std::process::Command::new("erl")
            .args(["-noshell", "-pa"])
            .arg(&dir)
            .args(["-s", "main", "main"])
            .output()
            .ok();
        let _ = std::fs::remove_dir_all(&dir);
        output
    }

    #[test]
    fn emitted_diamond_runs_under_erlc() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        let mut script = emit_module(&mut context, &module).expect("emits");
        // No `main` in this module, so the emitter adds an empty one;
        // swap its body for the probe calls.
        script = script.replace(
            "main() ->\n    io:setopts(standard_io, [{encoding, unicode}]),\n    ets:new(xheap, [named_table, public, set]),\n    ok.",
            "main() ->\n    io:setopts(standard_io, [{encoding, unicode}]),\n    ets:new(xheap, [named_table, public, set]),\n    io:format(\"~p~n\", [xas_int(xfn_pick({int, 3}, {int, 3}))]),\n    io:format(\"~p~n\", [xas_int(xfn_pick({int, 3}, {int, 4}))]),\n    halt(0).",
        );

        let Some(output) = run_with_erlc(&script, "diamond") else {
            eprintln!("erlc unavailable; emitted script checked textually only");
            assert!(script.contains("xfn_pick("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "compiled probe failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "10\n20\n"
        );
    }

    fn narrow_ssa() -> SsaFunction {
        let mut dest_value = int_value(0, SsaValueKind::Instruction);
        dest_value.ty = MirType::Int(8);
        SsaFunction {
            name: "narrow".to_string(),
            parameters: vec![0],
            parameter_types: vec![MirType::Int(64)],
            return_type: MirType::Int(8),
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![SsaInstruction::Cast {
                    dest: 1,
                    value: SsaOperand::Value(0),
                    ty: MirType::Int(8),
                }],
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(1)),
                },
            }],
            values: vec![int_value(0, SsaValueKind::Parameter(0)), dest_value],
        }
    }

    #[test]
    fn selected_trunc_cast_runs_under_erlc() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &narrow_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        x_xir::select_target_casts(
            &mut context,
            &mut module,
            &x_abi::TargetSpec::x86_64_linux(),
        )
        .expect("cast selection verifies");
        let mut script = emit_module(&mut context, &module).expect("emits");
        script = script.replace(
            "main() ->\n    io:setopts(standard_io, [{encoding, unicode}]),\n    ets:new(xheap, [named_table, public, set]),\n    ok.",
            "main() ->\n    io:setopts(standard_io, [{encoding, unicode}]),\n    ets:new(xheap, [named_table, public, set]),\n    io:format(\"~p~n\", [xas_int(xfn_narrow({int, 300}))]),\n    halt(0).",
        );

        let Some(output) = run_with_erlc(&script, "trunc") else {
            eprintln!("erlc unavailable; emitted script checked textually only");
            assert!(script.contains("xwrap(xas_int("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "compiled probe failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "44\n"
        );
    }

    #[test]
    fn selected_cmp_runs_under_erlc() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        x_xir::select_target_cmps(
            &mut context,
            &mut module,
            &x_abi::TargetSpec::x86_64_linux(),
        )
        .expect("cmp selection verifies");
        let mut script = emit_module(&mut context, &module).expect("emits");
        // No `main` in this module, so the emitter adds an empty one;
        // swap its body for the probe calls.
        script = script.replace(
            "main() ->\n    io:setopts(standard_io, [{encoding, unicode}]),\n    ets:new(xheap, [named_table, public, set]),\n    ok.",
            "main() ->\n    io:setopts(standard_io, [{encoding, unicode}]),\n    ets:new(xheap, [named_table, public, set]),\n    io:format(\"~p~n\", [xas_int(xfn_pick({int, 3}, {int, 3}))]),\n    io:format(\"~p~n\", [xas_int(xfn_pick({int, 3}, {int, 4}))]),\n    halt(0).",
        );

        let Some(output) = run_with_erlc(&script, "cmp") else {
            eprintln!("erlc unavailable; emitted script checked textually only");
            assert!(script.contains("xfn_pick("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "compiled probe failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "10\n20\n"
        );
    }

    #[test]
    fn backend_registry_legalizes_and_emits() {
        use x_codegen::BackendRegistry;

        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);

        let mut registry = BackendRegistry::new();
        registry.register("erlang", ErlangXirBackend);
        let backend = registry.get_mut("erlang").expect("registered backend");
        backend
            .legalize(
                &mut context,
                &mut module,
                &x_abi::TargetSpec::x86_64_linux(),
            )
            .expect("legalizes");
        let mut out: Vec<u8> = Vec::new();
        let output = backend.emit(&context, &module, &mut out).expect("emits");
        assert!(
            String::from_utf8_lossy(&out).contains("xfn_pick("),
            "emitted text missing pick"
        );
        assert_eq!(output.primary.expect("primary artifact").name, "main.erl");
    }
}
