# Bloodity Roadmap

**Bloodity** is a transpiler written in [Blood](https://blood-lang.org) that compiles a
Blood contract dialect straight to **Solidity** or **Yul**.

> Status: pre-alpha. Nothing here is audited. Do not deploy output to mainnet.

## Why a dialect, not all of Blood

Blood is a general-purpose systems language: heap allocation, structured concurrency,
services, the file system. The EVM has none of that. Transpiling *all* of Blood would
mean writing an EVM-targeted garbage-free runtime and failing on 90% of real programs.

Bloodity instead defines **Blood-EVM**: a strict subset of Blood syntax that already
parses and type-checks as real Blood, chosen so every construct has an obvious,
auditable mapping onto EVM semantics. You write real `.blood` files, `blood check`
them with the real compiler, and Bloodity lowers them to `.sol` or `.yul`.

Anything outside the subset is a hard compile error with a span, never a silent
mistranslation. That property is the product.

## The mapping

| Blood | Solidity | Yul |
|---|---|---|
| `namespace token` | `contract Token` | `object "Token"` |
| `@storage struct State { .. }` | state variables | sequential storage slots |
| `pub fn f(..) -> T` | `function f(..) external returns (T)` | selector arm in the dispatcher |
| `priv fn f(..)` | `function f(..) internal` | plain Yul function |
| `needs { }` (no effects) | `pure` | no storage/env opcodes emitted |
| `needs { Storage }` (read-only) | `view` | `sload` only |
| `needs { mut Storage }` | non-payable | `sload` + `sstore` |
| `needs { Value }` | `payable` | no `callvalue` guard |
| `fails { E }` | `revert E(..)` | `revert` with the error selector |
| `Map<address, u256>` | `mapping(address => uint256)` | `keccak256(key . slot)` |
| `assert c` | `require(c)` | `if iszero(c) { revert(0,0) }` |
| `ensures { r => .. }` | post-condition `assert` | post-condition check |
| `u256`, `address`, `bytes32` | same | same |

## Phases

### v0.1 — Front end and the Solidity backend
The walking skeleton: one real ERC-20 in, compiling Solidity out.

- [ ] `lex` — tokenizer over the Blood-EVM subset (identifiers, numeric literals with
      `_`, `0x`, strings, attributes, `//` and `///` comments, operators).
- [ ] `ast` — declaration, statement and expression types.
- [ ] `parse` — recursive-descent parser; Pratt loop for binary operators.
- [ ] `diag` — diagnostics carrying byte spans, rendered with the offending line.
- [ ] `emit_sol` — Solidity emitter: pragma, contract, state, events, errors, functions.
- [ ] `cli` — `bloodity build FILE --target sol -o OUT`.
- [ ] Golden tests: `tests/cases/*.blood` against `*.expected.sol`.

**Done when** `bloodity build examples/erc20.blood --target sol | solc --bin -` succeeds.

### v0.2 — The Yul backend
Where the real work is. Solidity hides the ABI; Yul does not.

- [ ] Storage layout: sequential slot assignment, `keccak256` mapping slots, packing
      for types narrower than 32 bytes.
- [ ] Calldata decoding per parameter type, with a length check per argument.
- [ ] Return encoding; dynamic types (`bytes`, `string`) get a real head/tail layout.
- [ ] Selector dispatcher: `shr(224, calldataload(0))` over a sorted switch.
- [ ] Free-memory-pointer discipline, initialised to `0x80` in the constructor.
- [ ] `object "C" { code { .. } object "C_deployed" { code { .. } } }` wrapping.

**Done when** the same ERC-20 lowered to Yul and to Solidity produce byte-identical
*behaviour* under a differential test, and `solc --strict-assembly` accepts the Yul.

### v0.3 — Types and semantics
- [ ] Integer widths `u8`..`u256`, `i256`, with checked arithmetic by default and
      `@overflow(wrap)` lowering to `unchecked`/raw `add`.
- [ ] Fixed arrays, dynamic arrays, nested mappings, structs in storage and memory.
- [ ] `event` declarations: indexed topics, non-indexed data, `log0`..`log4`.
- [ ] Custom errors with ABI-encoded parameters.
- [ ] `match` over enums lowering to a `switch`.

### v0.4 — Effects become mutability
The piece a hand-written Solidity port always gets wrong.

- [ ] Infer `pure` / `view` / `payable` from the `needs { .. }` clause, and *verify*
      it: emitting an `sstore` from a `view` function is a transpiler bug, so assert it
      cannot happen rather than trusting the annotation.
- [ ] Reject implicit external calls; every `call` is an explicit declared effect.
- [ ] `needs { Reentrant }` as the only way to call out mid-state-change, so the
      absence of that effect is a machine-checked no-reentrancy proof.

### v0.5 — Ownership becomes memory safety
- [ ] Map Blood `move` / `mut` / borrow onto memory-vs-storage pointers, so the
      Solidity `storage` / `memory` / `calldata` choice is derived, not written.
- [ ] Use Blood's ownership checker (already run by `blood check`) to statically rule
      out aliasing a storage struct while mutating it.

### v0.6 — Tooling and trust
- [ ] `bloodity check` — subset conformance only, no output.
- [ ] Source maps from Yul back to `.blood` byte spans.
- [ ] `solc` round-trip harness in CI on every case.
- [ ] Differential fuzzing: Blood interpretation of a contract vs. its EVM execution,
      driven by Blood's own property testing and shrinking.
- [ ] Gas snapshots per case, diffed per commit.

### v1.0
- [ ] The subset is specified in prose, not just implied by the parser.
- [ ] Every rejection has a documented reason and a suggested rewrite.
- [ ] An external audit of the lowering, not just the output.

## Non-goals

- Compiling arbitrary Blood. Allocation, tasks, the file system and FFI stay out.
- Competing with `solc` on gas. Correctness and auditability first.
- A new language. Blood-EVM is Blood; the real compiler is the syntax authority.

## Layout

```
lex.blood        tokenizer
ast.blood        syntax tree
parse.blood      recursive-descent parser
diag.blood       spans and rendered errors
layout.blood     storage slots and ABI layout
emit_sol.blood   Solidity backend
emit_yul.blood   Yul backend
cli.blood        argument parsing and file IO
main.blood       entry point
examples/        contracts in the subset
tests/cases/     golden input/output pairs
docs/            the GitHub Pages site
```
