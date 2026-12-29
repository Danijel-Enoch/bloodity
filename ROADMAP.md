# Bloodity Roadmap

**Bloodity** is a transpiler written in [Blood](https://blood-lang.org) that compiles a
Blood contract dialect straight to **Solidity** or **Yul**.

> Status: pre-alpha. Nothing here is audited. Do not deploy output to mainnet.

## Why a dialect, not all of Blood

Blood is a general-purpose systems language: heap allocation, structured concurrency,
services, the file system. The EVM has none of that. Transpiling *all* of Blood would
mean writing an EVM-targeted garbage-free runtime and failing on 90% of real programs.

Bloodity instead defines **Blood-EVM**: a Blood-shaped contract dialect, chosen so every
construct has an obvious, auditable mapping onto EVM semantics.

Anything outside the dialect is a hard compile error with a line and a caret, never a
silent mistranslation. That property is the product.

### Blood-shaped, not yet Blood

Blood-EVM is not valid Blood today, and the extension says so: examples are `.bevm`, not
`.blood`. Exactly four things are missing, and they are all additive:

| Missing | What it needs |
|---|---|
| `u8`..`u256`, `address`, `bytes32` | refinement types over Blood integers |
| `Storage`, `Sender`, `Block`, `Value` | declared Blood services |
| `event Name(..)` | a `@derive(Event)` on a struct, or a macro |
| `assert c else .E` | a Blood-side spelling, or keep it dialect-only |

A `blood-evm` support package supplying those turns every `.bevm` file into a real
`.blood` file that `blood check` accepts. That is v0.3, and until it lands, claiming the
real compiler checks the dialect would be false.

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

### v0.1 — Front end and the Solidity backend ✅ shipped
The walking skeleton: one real ERC-20 in, compiling Solidity out.

- [x] `lex` — tokenizer over the dialect (identifiers, `_` and `0x` numerals, strings,
      attributes, `//` and `///` comments, one- and two-byte operators).
- [x] `ast` — declaration, statement and expression types.
- [x] `parse` — recursive-descent parser; Pratt loop for binary operators.
- [x] `sema` — scope resolution, local type inference, storage layout.
- [x] `diag` — diagnostics carrying byte offsets, rendered with the line and a caret.
- [x] `emit_sol` — pragma, contract, state, errors, events, constructor, functions,
      NatSpec pass-through, precedence-minimal parentheses.
- [x] `cli` — `bloodity build FILE --target sol|yul -o OUT`, and `bloodity check`.
- [x] Tests covering every stage.

**Done:** `./bloodity build examples/erc20.bevm --target sol` compiles under `solc 0.8.20`.

### v0.2 — The Yul backend 🟡 mostly shipped
Where the real work is. Solidity hides the ABI; Yul does not.

- [x] Storage layout: sequential slot assignment and `keccak256(key . slot)` mapping slots,
      nested to any depth.
- [x] Calldata decoding per parameter, range-checked — a dirty high word **reverts** rather
      than being masked, because a client sending one is sending a value it did not mean.
- [x] Selector dispatcher over `shr(224, calldataload(0))`, with real keccak256 selectors.
- [x] Getters for `pub` state, matching the ones Solidity synthesises — without them the two
      backends would expose different ABIs from one source.
- [x] Free-memory-pointer discipline, initialised to `0x80`.
- [x] `object "C" { code { .. } object "C_deployed" { code { .. } } }` wrapping, with a
      parameterless `init` as the constructor.
- [x] Checked arithmetic by default, with a range check after narrow-width arithmetic.
- [x] `logN` emission with real event topics.
- [x] Only the helpers a contract actually references are emitted.
- [x] **ABI parity harness** — `tools/verify.sh` compiles both outputs with `solc` and diffs
      the selector tables. Both examples pass.
- [ ] Return encoding for dynamic types (`bytes`, `string`, arrays): real head/tail layout.
      Today these are a hard failure, not a wrong offset.
- [ ] Constructor arguments appended after the runtime code.
- [ ] Storage packing for types narrower than 32 bytes (today: one field per slot, which
      over-allocates but cannot mispack).
- [ ] Differential *execution*, not just ABI: run both outputs on the same calls.

**Done when** the Solidity and the Yul agree on behaviour under a differential test, not
only on their ABI.

### v0.3 — Real Blood, and the rest of the type system
The claim on the tin becomes literally true.

- [ ] `blood-evm` support package: `u8`..`u256`, `address` and `bytes32` as refinement
      types; `Storage`, `Sender`, `Block` and `Value` as declared services; `event` as a
      derive. Examples become `.blood` files that `blood check` and `blood test` accept.
- [ ] `@overflow(wrap)` lowering to `unchecked` / raw `add`.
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
- [x] `bloodity check` — dialect conformance only, no output.
- [x] `solc` round-trip harness, run in CI on every example.
- [ ] Source maps from Yul back to source byte spans.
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
ast.blood        syntax tree, types, mutability
parse.blood      recursive-descent parser
sema.blood       scopes, local inference, storage layout
abi.blood        canonical signatures, keccak selectors and topics
diag.blood       byte offsets rendered as line, column and caret
emit_sol.blood   Solidity backend
emit_yul.blood   Yul backend
main.blood       CLI and entry point
*_tests.blood    tests, beside what they test
examples/*.bevm  contracts in the dialect
tools/verify.sh  solc round-trip and ABI-parity harness
docs/            the GitHub Pages site
```
