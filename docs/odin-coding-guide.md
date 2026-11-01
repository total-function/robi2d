# Odin coding guide

Rules for the Odin implementation: `engine/`, `game/`, `tests/`, and the build
scripts. Follow them when you write code and when you review it.

## 1. Scope

This guide covers **Odin only**. It does not cover `.gla` source.

| Source | Rules |
|---|---|
| `engine/`, `game/`, `tests/`, `tools/*.sh` | this guide, with the engine exception in section 2 |
| `.gla` source, test fixtures | the language spec, and `glad fmt` once it exists ([GLA-128]) |

Do not apply these rules to `.gla` files. A reviewer who flags an Odin rule in
a `.gla` file is wrong.

Sections 5 and 6 describe the Gladiator VM. They do not apply to `engine/`.

## 2. Naming

### Cases

Adopted from the Odin naming and style convention
(<https://github.com/odin-lang/examples/wiki/Naming-and-style-convention>),
without change.

| Thing | Case | Example |
|---|---|---|
| Types and enum values | `Ada_Case` | `Value`, `Choicepoint`, `Status.Ok` |
| Procedures and local variables | `snake_case` | `arena_alloc_block` |
| Import names | `snake_case`, prefer one word | `import "core:mem"` |
| Constants | `SCREAMING_SNAKE_CASE` | `MAX_CHOICE_DEPTH` |

### Procedure names carry the file prefix

This is our one delta from the upstream convention, which uses plain
`snake_case` for procedures.

> Every top-level procedure in a file is named
> `<file_prefix>_<procedure_name>`.

**`<file_prefix>` is the file name without its extension.** No list of
prefixes exists. The file name is the list.

```text
runtime/arena.odin        prefix `arena`        arena_alloc, _arena_free
runtime/write_log.odin    prefix `write_log`    _write_log_append
compiler/lexer.odin       prefix `lexer`        lexer_next_token
```

Reason: Odin has no file-scoped namespace inside a package. The prefix gives
you one, so `arena_alloc` and `state_alloc` can coexist in `package runtime`
without reading as a family.

One exception: the host operations that D-0060 and spec/15 §The API name
exactly keep their spec spelling. `load`, `call`, `drain`, `snapshot`, and
`restore` carry no file prefix, because the embedding contract fixes those
names. Their helpers still follow the rule, for example
`api_program_load_destroy`.

This applies to top-level procedures only. Types keep `Ada_Case` and are named
for what they are. A multi-word type name is a compound noun (`Write_Log`,
`Value_Sequence`, `Arena_Block`): the file prefix is a procedure rule and is
neither required nor banned in a type name. Pick a name that reads without
its file: `Arena_Block` yes, `Block` no. Local variables and parameters keep plain `snake_case`.

### Abbreviations

> A name is spelled out unless the short form is on the list below.

A name that is not on the list is spelled out. The list does not grow to suit
a new case, because a list that grows on demand settles nothing.

| Allowed | Means |
|---|---|
| `alloc` | allocator, allocate |
| `buf` | buffer |
| `dst` | destination |
| `err` | error |
| `idx` | index |
| `len` | length |
| `num` | number |
| `src` | source |
| `str` | string |
| `tmp` | temporary |
| `vm` | virtual machine |

Words that are not abbreviations are never restricted: `ok`, `value`, `count`,
`name`, `kind`, `size`.

```text
wrong:  tok, ptr, elem, arg, res, cfg, spec, impl
right:  token, pointer, element, argument, result, config, specification
```

### Engine exception

`engine/` uses a small set of subsystem and graphics terms that predate this
guide. They are allowed in `engine/` only.

- The `ui_*.odin` files share one `ui_` subsystem prefix: public names use
  `ui_`, private names use `_ui_`, and types use `UI_`. Treating each file as
  its own prefix would rename 107 procedures and break the public API.
- `Vec2`, `Vec3`, `Vec4`, `Rect`, `ctx`, `id`, and the `k2` import alias are
  the engine's graphics vocabulary. Spell them out only when a name would
  otherwise be ambiguous.

Do not use these short forms in new code outside `engine/`.

## 3. Visibility

Odin has three states. A name marks the first two with a leading underscore.

| State | Attribute | Name | Reachable from |
|---|---|---|---|
| Exported | none | `prefix_name` | any package |
| Package-private | `@(private)` | `_prefix_name` | any file in the package, tests included |
| File-private | `@(private="file")` | `_prefix_name` | the same file only |

> A name starting with `_` carries `@(private)` or `@(private="file")`. A name
> without a leading underscore carries neither.

That is the whole rule, and a reviewer can check it without reading any code.

Two notes on the spelling. `@(private)` is the same as
`@(private="package")`. And `@private`, with no parentheses, is not Odin
syntax and will not compile.

Choose the narrowest state that works. If a file-private name needs a test,
move it to `@(private)`, which is a one-attribute change and never widens the
exported surface.

## 4. Returns

> Every `return` in a procedure with named results names those results. A
> naked return is forbidden.

```odin
// wrong
add_scaled :: proc(a, b: int) -> (total: int) {
	total = a + 2*b
	return
}

// right
add_scaled :: proc(a, b: int) -> (total: int) {
	total = a + 2*b
	return total
}
```

Reasons. The value is set far from the `return`, so the reader has to trace
back. And `defer` cannot change named results in Odin, because it runs after
the values are returned, so a `defer` that tries to fix a result silently does
nothing.

A `return` in a procedure with no results is not a naked return. Early exits
in void procedures are fine.

```odin
_write_log_discard :: proc(log: ^Write_Log, index: int) {
	if index < 0 {
		return
	}
	// ...
}
```

## 5. Allocation

The build's memory model is arenas: Gladiator values live in arenas and are
counted by the memory limit (D-0002, D-0077). The rules follow.

> `runtime/` never reads `context.allocator` for Gladiator data. Gladiator
> data lives in an arena.

> VM bookkeeping takes an explicit allocator. It is never implicit.

Bookkeeping means the arena registry, the choice stack, the trace buffer, and
similar machinery. It is not Gladiator data and is not counted by the memory
limit (D-0081 keeps the event buffer cap separate).

Pass the allocator, the way `odinfmt` does:

```odin
arena: mem.Arena
mem.arena_init(&arena, make([]byte, 50 * mem.Megabyte))
arena_allocator := mem.arena_allocator(&arena)

format_file(path, config, arena_allocator)
```

> Arena growth that fails is a recoverable failure, not a panic (D-0078).

> A map belongs to the arena that owns its lifetime. `arena_reset` invalidates
> every map allocated from that arena. A map that grows or frees at runtime
> belongs on the heap, because arena free is a no-op.

The caller sees `failure` or `exhausted(memory)`. See section 6.

## 6. Failure and bugs

Two channels. They are never converted into each other.

| | Language failure | VM bug |
|---|---|---|
| What it is | the program failed, or a budget ran out | an invariant the VM must hold is broken |
| How it travels | a return value | the poison status of D-0102 |
| Example | an index out of bounds, memory exhaustion | a handle resolves to a reallocated block |
| Spec | D-0016, D-0048, D-0077 | D-0102 |

> A VM bug never becomes `failed` or `exhausted`. A language failure never
> becomes an `assert`.

Turning a bug into `failed` would let a program treat a corrupt VM as an
ordinary outcome and commit on top of it. Turning a failure into an `assert`
would kill a host over a divide by zero, and D-0016 says failure is a status
and never a trap.

### What to use for a bug

| Form | Use for |
|---|---|
| `assert(cond)` | an invariant the VM must hold |
| `unreachable()` | control flow the type system makes impossible |
| `panic(msg)` | never |

Do not `panic` with a message. If the condition is an invariant, it is an
`assert`. If it is impossible, it is `unreachable`. A `panic` with a message
is an `assert` that forgot its condition.

### What the host sees

When a bug is found, the VM sets the poisoned flag of D-0102 and returns that
status. Every later `call`, `snapshot`, and `drain` on that execution returns
the same status without running program code. `destroy_execution` still works.

Whether the process dies is the **host's** decision, not the library's.
`cli/` prints the status and exits 1 on it; it does not core dump. A host that
links `runtime/` keeps its other sessions.

## 7. Widths

Gladiator `int` is 64-bit signed on every target (D-0080). Odin `int` is
register-sized. Both are right in their own layer.

| Data | Type |
|---|---|
| Value lanes, bytecode operands, anything a program can observe | `i64`, `u64`, `f32`, `f64` |
| Indices, counts, lengths, sizes in VM code | `int` |

When a value crosses into the value representation, it is a sized type. When
it is only used to index or count inside the VM, it is `int`.

## 8. Style

Adopted from the Odin naming and style convention, without change.

- Compile cleanly with `-vet -strict-style -vet-tabs -disallow-do
  -warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing -vet-cast
  -vet-using-param`.
- Opening brace at the end of the line.
- Prefer `val := Some_Type {` over `val: Some_Type = {`.
- Prefer type inference.
- Use initializers when possible.
- Write `val: int` and `val := 5`.
- Do not overuse `defer`.
- Tabs for indentation, spaces for alignment.

The flags do most of the work here. They catch unused variables, shadowing,
and tab misuse as build failures.

`make check` runs the full set except `-disallow-do`. `vendor/karl2d` still
uses `do`, so the flag fails on the dependency. The engine and game sources
have no `do`.

## 9. Formatting

`odinfmt` formats the code. It ships with `ols`
(<https://github.com/DanielGavin/ols>) and lands in `.tools/ols/` when you run
`make ols`. Its configuration is `odinfmt.json`, pinned at the repo root.

`odinfmt` has no check mode. It takes one path per call. The check is:

```sh
for dir in engine game tests; do odinfmt -path:"$dir/" -w; done
git diff --quiet
```

A non-zero exit means a file was not formatted. The command names the source
dirs on purpose. `vendor/` and `.tools/` are downloaded trees, and the build
must not rewrite them.

`make fmt` runs `odinfmt` on `engine/`, `game/`, and `engine_sdl3/`.
`tests/` is not in that list yet, and three integration test files are
unformatted. `docs/roadmap.md` 5.1 adds `tests/` to `make fmt` and to the vet
gate. The shell scripts in `tools/` follow `shfmt` and `shellcheck`.

`odinfmt.json` holds the defaults except for two deliberate choices:
`newline_style` is `LF`, because the repo uses Unix line endings, and
`convert_do` is `true`, which matches the `-disallow-do` vet flag.

## 10. Tests

> Unit tests live beside the source, in the same package.

`engine/camera.odin` gets `engine/camera_test.odin`, both `package engine`.
Tests reach every name in the package, including `@(private)` names. They do
not reach `@(private="file")` names declared in another file.

`tests/` holds end-to-end and integration runs that need their own package.

A test is an `@(test)` procedure taking `^testing.T`, named
`<subject>_<behavior>`, with Given-When-Then comments.

```odin
@(test)
arena_block_is_reclaimed_at_owner_exit :: proc(t: ^testing.T) {
	// Given an arena owned by a procedure
	// When the procedure returns
	// Then the arena's block is reclaimed
}
```

Test procedures use the subject as their prefix, not the test file's prefix.
Helpers and types in a test file may do the same, so the test reads as one
story.

Use `testing.expect`, `expect_value`, and `expectf` for the checks. Prefer
`expect_value` when comparing one value to another, because it builds the
message for you.

The runner tracks memory by default and reports leaks and bad frees. That is
free enforcement of section 5.

## 11. Review contract

Rules come in two kinds. A reviewer's job differs for each.

**Mechanical.** A tool settles these. A reviewer runs the tool and does not
argue with the result.

- Section 3 visibility. The underscore and the attribute must agree.
- Section 8 style. The vet flags catch it.
- Section 9 formatting. `odinfmt` settles it.

**Judgement.** A reviewer decides these and says why.

- Section 2 names, including whether a short form is on the allowlist.
- Section 4 where a `return` is hard to read.
- Section 6 whether a condition is an invariant or a recoverable failure.
- Section 10 whether a test proves what it claims.

When a review disagrees with a mechanical rule, the tool wins and the rule is
changed in this file, not in the review.
