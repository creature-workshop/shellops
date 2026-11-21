# ADR.64: A kind is declared in a file the compile reads, `@kind.<name>()` with one function for each method

- Status: approved
- Date: 2026-11-16
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/715
- Implementation: OPS-1572, then OPS-1502

## Context

A kind is an interface, and a plugin implements it. Today the interface is
written in two places inside the kind's module. The module's doc lists the
methods in prose, and two strings name them for the loader:

```sh
__profile__METHODS="summary needs run report totals"
__profile__REQUIRED="summary run report totals"
```

Nothing can read those strings without loading the module, and the compile
runs before any module loads. So the compile can hold a plugin to its kind
for one kind only, the type kind, whose strings are kept in a file of
plain shell for that purpose.

[ADR.9@shellops](000009-engine-compiles-contracts.md) rules that a kind is
a declaration, and that a plugin which does not answer it is refused when
it is compiled, not when it is first called.
[ADR.14@shellops](000014-role-signatures-declared-on-the-kind.md) puts a
method's signature on that declaration. Neither gives the declaration a
form in shell.

## Decision

A kind is declared in a file named `<name>.kind.op.sh`, beside the kind's
module. The file defines `@kind.<name>()` with one inner function for each
method. The body of the kind and the body of each method state what is
declared about it, and the file has no doc block:

```sh
@kind.type() {
  @help.short "A struct scalar: which values it has, and how one is made."
  @help.details \
    "Loading a type named <name> defines @is_<name>, which checks a value," \
    "and @<name>, which makes one."

  @is() {
    @required
    @help.short "Succeeds when <value> is a struct value of the type."
  }

  @from() {
    @required
    @help.short "Prints the struct value made from the shell value <value>."
  }

  @default() {
    @optional
    @help.short "Prints the type's zero value."
  }

  @new() {
    @optional
    @help.short "Prints a struct value of the type made from several parts."
  }

  @values() {
    @optional
    @help.short "Prints the closed set of the type's values."
  }
}
```

- A method is `@required` or `@optional`, and its body says which. Shell
  rejects a function with an empty body, so each method's body needs a
  command, and a bare `:` would say nothing. This one says what a reader
  needs to know. A method whose body says neither fails the compile.
- `@help.short` states in one line what the kind is, or what the method
  means. Its one argument is a literal string. A kind or a method with no
  `@help.short` fails the compile.
- `@help.details` is optional. It states the prose that the other
  statements do not, in literal strings, one for each line. With
  `--file <path>` it names a text file beside the declaration, and the
  compile reads the text from there. A table shows the short text only.
  Usage shows the short text, then what is generated, then the details.
- A declaration in a file named `_<name>.kind.op.sh` is private. The
  compile refuses a plugin of that kind outside the directory of the
  module that declares it.
- These four statements are descriptors. They describe the contract and
  define nothing that a plugin has. A value or a constant that every
  plugin has is a method that prints it.
- Every plugin may define `needs`, and no declaration lists it.
- The compile reads every declaration of the owner and of shellops before
  it lowers a plugin. It holds each plugin to the declaration of its kind,
  and a plugin that does not answer it fails the compile, naming kind,
  plugin and method.
- A plugin whose kind nothing declares has no interface to answer, so it
  is not a plugin. It fails the compile, naming the plugin and the kind.
- The compile reads the file as text. It never imports the file or runs
  it, and makes no function from it. A body has only the statements
  above and, in the kind's body, the methods. Anything else in a body
  fails the compile.
- The compile writes each declaration as one SILT document in the
  program's corpus, the documents that together describe every declared
  thing in every module. The document of the type kind, with three of
  its methods left out:

  ```
  0."namespace":str="kind"
  0."identifier":str="type"
  0."help":map
  1."short":str="A struct scalar: which values it has, and how one is made."
  1."details":str="Loading a type named <name> defines @is_<name>, which checks a value,\nand @<name>, which makes one."
  0."methods":map
  1."is":map
  2."required":bool=true
  2."help":map
  3."short":str="Succeeds when <value> is a struct value of the type."
  1."default":map
  2."required":bool=false
  2."help":map
  3."short":str="Prints the type's zero value."
  ```

- The kinds library reads a kind's methods from the kind's document, so
  a kind's module keeps no list of its own and passes none.
- A consumer declares a kind of its own in the same way.

## Consequences

- A reader learns a kind's interface from one file, and the module's doc
  stops listing the methods.
- The type kind is declared first, and `lib/structs/methods.sh` goes. Each
  other kind is declared before the compile lowers its plugins (OPS-1502).
- Until the last of shellops' kinds is declared, a plugin of a kind that
  is not declared yet loads as it does today. From then on the compile
  refuses it.
- The corpus replaces the `.tree.json` that the compile writes for each
  module
  ([ADR.39@shellops](000039-help-and-the-reference-are-two-renderings-of-one-tree.md)).
  Which other documents the corpus has, and their shape, is a later
  record (OPS-1872).
- The lexer and the parser that the compile reads a declaration with are
  a later record (OPS-1874).
- A method's signature (ADR.14) has a place to be written: the method's
  body. What it may say there is a later record.
- Whether the programs a plugin names in `needs` join the tools that a
  project installs is a later record (OPS-468).
- The functions each kind's module repeats, its load, its scan and one
  wrapper for each method, could be derived from the declaration. This
  record does not decide that.
- Whether the word is kind or trait (OPS-1579) changes the file's suffix
  and the outer function's name, and nothing else here.
