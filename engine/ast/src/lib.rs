#![allow(dead_code)]

#[derive(Debug, Clone)]
pub struct File {
  pub items: Vec<TopLevel>,
}

#[derive(Debug, Clone)]
pub enum TopLevel {
  Use(UseDecl),
  Env(EnvBlock),
  Pipeline(PipelineDecl),
  Comment(Comment),
}

#[derive(Debug, Clone)]
pub struct UseDecl {
  pub path: UsePath,
  pub alias: Option<String>,
  pub span: AstSpan,
}

#[derive(Debug, Clone)]
pub struct UsePath {
  pub segments: Vec<String>,
  pub raw: String,
}

impl UsePath {
  pub fn is_pipeline_import(&self) -> bool {
    self.raw.contains('/')
  }
}

/// Top-level `env = { ... }` block of typed environment entries.
#[derive(Debug, Clone)]
pub struct EnvBlock {
  pub entries: Vec<EnvEntry>,
  pub span: AstSpan,
}

/// One `@<type> NAME: <default>` entry. Field names track the IR `env.entry`
/// roles (`type`, `default`) from `ir_schema.md`.
#[derive(Debug, Clone)]
pub struct EnvEntry {
  pub name: String,
  pub ty: String,
  pub default: Option<Expr>,
  pub span: AstSpan,
}

#[derive(Debug, Clone)]
pub struct PipelineDecl {
  pub name: String,
  pub markers: Vec<PipelineMarker>,
  pub is_main: bool,
  pub block: ImperBlock,
  pub span: AstSpan,
}

#[derive(Debug, Clone, PartialEq)]
pub enum PipelineMarker {
  Remote,
  Dangerous,
  Deprecated,
}

#[derive(Debug, Clone)]
pub struct ImperBlock {
  pub body: Vec<Statement>,
  pub span: AstSpan,
}

#[derive(Debug, Clone)]
pub enum Statement {
  Step(Step),
  Binding(Binding),
  Branch(Branch),
  Comment(Comment),
}

#[derive(Debug, Clone)]
pub struct Step {
  pub path: Vec<String>,
  /// The fully modeled `( ArgList? )` call. An empty `()` is an `Invocation`
  /// with no args — the opaque balanced-paren blob is gone.
  pub invocation: Invocation,
  pub needs: Vec<NeedRef>,
  pub wants: Vec<NeedRef>,
  pub export: Option<String>,
  pub name: Option<String>,
  pub span: AstSpan,
}

impl Step {
  pub fn qualified_name(&self) -> String {
    self.path.join(".")
  }
}

/// A step's `( ArgList? )` argument list, modeling every surface form:
/// positional atoms, `key: value` named args, `...$x` spreads, and object
/// literal arg values. The span covers the parens inclusive.
#[derive(Debug, Clone)]
pub struct Invocation {
  pub args: Vec<InvocationArg>,
  pub span: AstSpan,
}

/// One argument inside an `Invocation`: a kind plus the source span it
/// covers. Equality is structural — spans are not compared — mirroring
/// `Expr`, so tests can match on shape alone.
#[derive(Debug, Clone)]
pub struct InvocationArg {
  pub kind: InvocationArgKind,
  pub span: AstSpan,
}

impl PartialEq for InvocationArg {
  fn eq(&self, other: &Self) -> bool {
    self.kind == other.kind
  }
}

#[derive(Debug, Clone, PartialEq)]
pub enum InvocationArgKind {
  Positional(ArgValue),
  Named { name: String, value: ArgValue },
  Spread(String),
}

/// A named or positional argument's value: a single atom, or an object
/// literal `{ key: atom ... }` (the `ArgValue` grammar production).
#[derive(Debug, Clone, PartialEq)]
pub enum ArgValue {
  Atom(ArgAtom),
  Object(Vec<ObjectEntry>),
}

/// A leaf argument atom (`Atom = Literal | VarRef | IDENT`). Unquoted
/// identifiers cover the spec's `[a-zA-Z0-9._/@:+-]+` unquoted-atom surface.
#[derive(Debug, Clone, PartialEq)]
pub enum ArgAtom {
  Ident(String),
  Literal(String),
  Var(String),
}

/// One `ObjKey ':' Atom` entry inside an object-literal arg value.
#[derive(Debug, Clone, PartialEq)]
pub struct ObjectEntry {
  pub key: ObjectKey,
  pub value: ArgAtom,
}

/// An object-literal key (`ObjKey = IDENT | STRING_LIT`).
#[derive(Debug, Clone, PartialEq)]
pub enum ObjectKey {
  Ident(String),
  Literal(String),
}

/// Typed capture of a step's result: `@<type> NAME = step()`.
#[derive(Debug, Clone)]
pub struct Binding {
  pub ty: String,
  pub name: String,
  pub step: Step,
  pub span: AstSpan,
}

/// Structured control flow. Surface `if` lowers into a branch of cases, per
/// the IR `branch`/`case`/`when` roles in `ir/control-flow.md`.
#[derive(Debug, Clone)]
pub struct Branch {
  pub cases: Vec<Case>,
  pub span: AstSpan,
}

#[derive(Debug, Clone)]
pub struct Case {
  pub when: Option<Expr>,
  pub body: ImperBlock,
  pub span: AstSpan,
}

/// An expression: a kind plus the source span it covers. Equality is
/// structural — spans are not compared — so tests and dedup logic can match
/// on shape alone.
#[derive(Debug, Clone)]
pub struct Expr {
  pub kind: ExprKind,
  pub span: AstSpan,
}

impl PartialEq for Expr {
  fn eq(&self, other: &Self) -> bool {
    self.kind == other.kind
  }
}

#[derive(Debug, Clone, PartialEq)]
pub enum ExprKind {
  Var(String),
  StringLit(String),
  Infix(InfixExpr),
}

/// Field names track the IR `expr` roles (`op`, `left`, `right`).
#[derive(Debug, Clone, PartialEq)]
pub struct InfixExpr {
  pub op: InfixOp,
  pub left: Box<Expr>,
  pub right: Box<Expr>,
}

#[derive(Debug, Clone, PartialEq)]
pub enum InfixOp {
  Eq,
}

#[derive(Debug, Clone, PartialEq)]
pub enum NeedRef {
  Var(String),
  Pipeline(String),
  Name(String),
}

#[derive(Debug, Clone)]
pub struct Comment {
  pub kind: CommentKind,
  pub text: String,
  pub span: AstSpan,
}

#[derive(Debug, Clone, PartialEq)]
pub enum CommentKind {
  Inline,
  Block,
  Doc,
}

#[derive(Debug, Clone)]
pub struct AstSpan {
  pub file: String,
  pub start_line: usize,
  pub start_col: usize,
  pub end_line: usize,
  pub end_col: usize,
}

impl AstSpan {
  /// Placeholder span for synthesized nodes and test fixtures (the rustc
  /// `DUMMY_SP` pattern). Never points at real source.
  pub fn dummy() -> Self {
    AstSpan {
      file: String::new(),
      start_line: 0,
      start_col: 0,
      end_line: 0,
      end_col: 0,
    }
  }
}

/// Access to the source span every AST node carries.
///
/// New node types must be listed in the `impl_spanned!` call below (or
/// delegate per variant for enums); anything that reaches later phases
/// without an impl fails to compile at its first `Spanned` use site.
pub trait Spanned {
  fn span(&self) -> &AstSpan;
}

macro_rules! impl_spanned {
  ($($node:ty),+ $(,)?) => {
    $(impl Spanned for $node {
      fn span(&self) -> &AstSpan {
        &self.span
      }
    })+
  };
}

impl_spanned!(
  UseDecl,
  EnvBlock,
  EnvEntry,
  PipelineDecl,
  ImperBlock,
  Step,
  Invocation,
  InvocationArg,
  Binding,
  Branch,
  Case,
  Expr,
  Comment,
);

impl Spanned for TopLevel {
  fn span(&self) -> &AstSpan {
    match self {
      TopLevel::Use(node) => node.span(),
      TopLevel::Env(node) => node.span(),
      TopLevel::Pipeline(node) => node.span(),
      TopLevel::Comment(node) => node.span(),
    }
  }
}

impl Spanned for Statement {
  fn span(&self) -> &AstSpan {
    match self {
      Statement::Step(node) => node.span(),
      Statement::Binding(node) => node.span(),
      Statement::Branch(node) => node.span(),
      Statement::Comment(node) => node.span(),
    }
  }
}
