package main

type ImportSpec struct {
	Path  string
	Alias string // non-empty only when alias differs from last dot segment of Path
}

// Module represents one generated X module file (e.g. library/errors.x).
type Module struct {
	Name        string
	GoPkg       string
	DeclCount   int
	PlatformCnt int
	AsmCount    int
	Imports     []ImportSpec
	HeaderNotes []string
	Decls       []Decl
}

// Decl is a top-level declaration in an X module.
type Decl interface {
	isDecl()
}

type CommentDecl struct {
	Lines []string
}

func (*CommentDecl) isDecl() {}

type RecordField struct {
	Exported bool
	Name     string
	Type     XType
	Comment  string
}

type TypeParam struct {
	Name       string
	Constraint string
}

type RecordDecl struct {
	Exported   bool
	Name       string
	TypeParams []TypeParam
	Fields     []RecordField
	Doc        []string
}

func (*RecordDecl) isDecl() {}

type TypeAliasDecl struct {
	Exported   bool
	Name       string
	TypeParams []TypeParam
	Target     XType
	IsNewtype  bool
	Doc        []string
}

func (*TypeAliasDecl) isDecl() {}

type TraitMethod struct {
	Name   string
	Params []Param
	Return XType
}

type TraitDecl struct {
	Exported    bool
	Name        string
	TypeParams  []TypeParam
	SuperTraits []XType
	UnionTypes  []XType // For Go type-set constraints like Ordered
	Methods     []TraitMethod
	Doc         []string
}

func (*TraitDecl) isDecl() {}

type Param struct {
	Name       string
	Type       XType
	Mutable    bool
	IsVariadic bool
}

type Receiver struct {
	Name    string // "" when unnamed in Go (e.g. func (*noCopy) Lock())
	Type    XType  // full Go receiver type, preserving value vs pointer (&T) and generic args
	Mutable bool
}

type FunctionDecl struct {
	Exported   bool
	Receiver   *Receiver // nil for package-level function
	OwnerType  string    // kept empty or informational
	Name       string
	TypeParams []TypeParam
	Params     []Param
	Return     XType // nil means unit
	Body       *BlockStmt
	Doc        []string
}

func (*FunctionDecl) isDecl() {}

type ExternFuncDecl struct {
	Exported   bool
	Receiver   *Receiver
	OwnerType  string
	Name       string
	TypeParams []TypeParam
	Params     []Param
	Return     XType
	Doc        []string
}

func (*ExternFuncDecl) isDecl() {}

type ConstDecl struct {
	Exported bool
	Name     string
	Type     XType // optional
	Value    Expr
	Doc      []string
}

func (*ConstDecl) isDecl() {}

type VarDecl struct {
	Exported bool
	Mutable  bool
	Name     string
	Type     XType // optional
	Value    Expr  // optional
	Doc      []string
}

func (*VarDecl) isDecl() {}

type PlatformBlock struct {
	Condition string
	Decls     []Decl
}

func (*PlatformBlock) isDecl() {}

// XType represents a type expression in X.
type XType interface {
	isType()
}

type NamedType struct {
	Pkg  string // optional qualifier, e.g. "io" -> io::Reader
	Name string
}

func (*NamedType) isType() {}

type GenericType struct {
	Base XType
	Args []XType
}

func (*GenericType) isType() {}

type SliceType struct {
	Elem XType
}

func (*SliceType) isType() {}

type FixedArrayType struct {
	Elem XType
	Len  string
}

func (*FixedArrayType) isType() {}

type MapType struct {
	Key XType
	Val XType
}

func (*MapType) isType() {}

type PointerType struct {
	Elem XType
}

func (*PointerType) isType() {}

type RawPtrType struct{}

func (*RawPtrType) isType() {}

type TupleType struct {
	Elems []XType
}

func (*TupleType) isType() {}

type FuncType struct {
	Params []XType
	Return XType
}

func (*FuncType) isType() {}

type ChanType struct {
	Elem XType
}

func (*ChanType) isType() {}

type TraitObjectType struct {
	Methods []TraitMethod
}

func (*TraitObjectType) isType() {}

type AnonRecordType struct {
	Fields []RecordField
}

func (*AnonRecordType) isType() {}

type UnionType struct {
	Elems []XType
}

func (*UnionType) isType() {}

// Stmt represents a statement in X.
type Stmt interface {
	isStmt()
}

type BlockStmt struct {
	Stmts []Stmt
}

func (*BlockStmt) isStmt() {}

type CommentStmt struct {
	Text string
}

func (*CommentStmt) isStmt() {}

type LetStmt struct {
	Mutable  bool
	Mutables []bool // per-element mutability when len(Names) > 1
	Names    []string
	Type     XType // optional, only for single typed var without init or explicit annotation
	Value    Expr  // optional
}

func (*LetStmt) isStmt() {}

type AssignStmt struct {
	Op    string // "=", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>="
	Left  []Expr
	Right []Expr
}

func (*AssignStmt) isStmt() {}

type IncDecStmt struct {
	Target Expr
	Op     string // "+= 1" or "-= 1"
}

func (*IncDecStmt) isStmt() {}

type ExprStmt struct {
	Expr Expr
}

func (*ExprStmt) isStmt() {}

type ReturnStmt struct {
	Values []Expr
}

func (*ReturnStmt) isStmt() {}

type IfStmt struct {
	Init Stmt // optional init statement wrapped before if
	Cond Expr
	Then *BlockStmt
	Else Stmt // *BlockStmt or *IfStmt or nil
}

func (*IfStmt) isStmt() {}

type WhenCase struct {
	Patterns []Expr // empty means default `_`
	BindVar  string // optional type-switch binding variable
	Body     *BlockStmt
}

type WhenStmt struct {
	Init  Stmt // optional
	Value Expr // nil for conditionless `when { ... }`
	Cases []WhenCase
}

func (*WhenStmt) isStmt() {}

type WhileStmt struct {
	Cond Expr
	Body *BlockStmt
}

func (*WhileStmt) isStmt() {}

type LoopStmt struct {
	Body *BlockStmt
}

func (*LoopStmt) isStmt() {}

type ForInStmt struct {
	Key   string
	Val   string
	Iter  Expr
	Body  *BlockStmt
}

func (*ForInStmt) isStmt() {}

type ForClassicStmt struct {
	Init Stmt
	Cond Expr
	Post Stmt
	Body *BlockStmt
}

func (*ForClassicStmt) isStmt() {}

type BreakStmt struct {
	Label string
}

func (*BreakStmt) isStmt() {}

type ContinueStmt struct {
	Label string
}

func (*ContinueStmt) isStmt() {}

type DeferStmt struct {
	Call Expr
}

func (*DeferStmt) isStmt() {}

type LabelStmt struct {
	Name string
}

func (*LabelStmt) isStmt() {}

type JumpStmt struct {
	Label string
}

func (*JumpStmt) isStmt() {}

type UnsafeStmt struct {
	Body *BlockStmt
}

func (*UnsafeStmt) isStmt() {}

type LocalTypeStmt struct {
	Decl Decl
}

func (*LocalTypeStmt) isStmt() {}

type GoSpawnStmt struct {
	Call Expr
}

func (*GoSpawnStmt) isStmt() {}

type SelectCase struct {
	Comm Stmt // LetStmt / AssignStmt / ExprStmt / nil (default)
	Body *BlockStmt
}

type SelectStmt struct {
	Cases []SelectCase
}

func (*SelectStmt) isStmt() {}

type ChanSendStmt struct {
	Chan Expr
	Val  Expr
}

func (*ChanSendStmt) isStmt() {}

// Expr represents an expression in X.
type Expr interface {
	isExpr()
}

type IdentExpr struct {
	Name string
}

func (*IdentExpr) isExpr() {}

type LitExpr struct {
	Raw string
}

func (*LitExpr) isExpr() {}

type ParenExpr struct {
	Inner Expr
}

func (*ParenExpr) isExpr() {}

type BinaryExpr struct {
	Op    string // "+", "-", "*", "/", "%", "<<", ">>", "&", "|", "^", "and", "or", "==", "!=", "<", "<=", ">", ">="
	Left  Expr
	Right Expr
}

func (*BinaryExpr) isExpr() {}

type UnaryExpr struct {
	Op      string // "-", "+", "not", "~", "&", "*", "<-"
	Operand Expr
}

func (*UnaryExpr) isExpr() {}

type CallExpr struct {
	Func    Expr
	Args    []Expr
	HasDots bool
}

func (*CallExpr) isExpr() {}

type MemberExpr struct {
	Base   Expr
	Member string
}

func (*MemberExpr) isExpr() {}

type StaticMemberExpr struct {
	Base   string // package alias or type name
	Member string
}

func (*StaticMemberExpr) isExpr() {}

type TypeMethodCallExpr struct {
	Type   XType
	Method string
	Args   []Expr
}

func (*TypeMethodCallExpr) isExpr() {}

type IndexExpr struct {
	Base  Expr
	Index Expr
}

func (*IndexExpr) isExpr() {}

type SliceExpr struct {
	Base Expr
	Low  Expr
	High Expr
	Max  Expr
}

func (*SliceExpr) isExpr() {}

type KeyValueField struct {
	Key   string
	Value Expr
}

type RecordLitExpr struct {
	Type   XType
	Fields []KeyValueField
	Elems  []Expr // positional struct literal fallback
}

func (*RecordLitExpr) isExpr() {}

type ArrayLitExpr struct {
	Type  XType // optional fixed/slice hint when non-empty
	Elems []Expr
}

func (*ArrayLitExpr) isExpr() {}

type MapEntry struct {
	Key   Expr
	Value Expr
}

type MapLitExpr struct {
	Entries []MapEntry
}

func (*MapLitExpr) isExpr() {}

type TupleExpr struct {
	Elems []Expr
}

func (*TupleExpr) isExpr() {}

type LambdaExpr struct {
	Params []Param
	Return XType
	Body   *BlockStmt
}

func (*LambdaExpr) isExpr() {}

type CastExpr struct {
	Expr Expr
	Type XType
}

func (*CastExpr) isExpr() {}

type TryAsExpr struct {
	Expr Expr
	Type XType
}

func (*TryAsExpr) isExpr() {}

type AssertAsExpr struct {
	Expr Expr
	Type XType
}

func (*AssertAsExpr) isExpr() {}

type TraitPatternExpr struct {
	Type XType
}

func (*TraitPatternExpr) isExpr() {}

type UnsafeExpr struct {
	Expr Expr
}

func (*UnsafeExpr) isExpr() {}

type RawExpr struct {
	Text string
}

func (*RawExpr) isExpr() {}

type RangeExpr struct {
	Start Expr
	End   Expr
}

func (*RangeExpr) isExpr() {}

type GenericInstExpr struct {
	Base     Expr
	TypeArgs []XType
}

func (*GenericInstExpr) isExpr() {}
