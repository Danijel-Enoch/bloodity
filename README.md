# Bloodity

**A transpiler, written in [Blood](https://blood-lang.org), that compiles Blood-EVM straight to Solidity or Yul.**

[Roadmap](ROADMAP.md) · [Website](https://danijel-enoch.github.io/bloodity/) · [Blood](https://github.com/anomalyco/blood)

> [!WARNING]
> Pre-alpha. The lowering is unaudited and incomplete. Do not deploy its output.

Bloodity reads **Blood-EVM** — a Blood-shaped contract dialect — and emits either Solidity or
Yul from one source, with the same ABI from both.

```sh
blood build -o bloodity
./bloodity build examples/erc20.bevm --target sol
./bloodity build examples/erc20.bevm --target yul
```

## Why

Not because Blood is a nicer syntax for Solidity. Because Blood already tracks, in the
language, the two things Solidity makes you track by hand:

- **Effects.** A function declares every service it touches in `needs { .. }`. That clause
  *is* `pure` / `view` / `payable` — derived, not annotated.
- **Ownership.** Blood checks aliasing at compile time with no garbage collector and no
  lifetime parameters. That check is what `storage` vs `memory` vs `calldata` is
  approximating, so the data location is derived too.

Anything outside the dialect is a hard error with a line and a caret. Bloodity never
silently mistranslates:

```
examples/bad.bevm:4:15: error: `while` is outside the Blood-EVM subset
    priv fn f() { while true { } }
                  ^
```

## What works today (v0.1)

- Lexer, parser and spanned diagnostics for the dialect.
- **Solidity backend**: contract, state variables, custom errors, events, constructors,
  NatSpec, derived state mutability, precedence-minimal parentheses.
- **Yul backend**: `object` pair, selector dispatcher with **real keccak256 selectors**,
  calldata decoding with range checks, mapping slots per the Solidity layout, checked
  arithmetic, `logN` with real topics, and only the helpers a contract actually uses.
- **ABI parity**: `./tools/verify.sh` compiles every example with `solc` through both
  backends and diffs the two selector tables. Both examples pass, including the public
  getters Solidity synthesises for `pub` state.
- 78 tests, zero lint findings.

ERC-20 selectors come out exactly right — `transfer(address,uint256)` is `0xa9059cbb`,
and the `Transfer` topic is `0xddf252ad…`, both asserted in the test suite.

## Honest about the name

Blood-EVM is *Blood-shaped*, not yet Blood: `event`, `u256`, `address` and the
`Storage` / `Sender` / `Block` effects are not things the real Blood compiler knows. That is
why the examples are `.bevm` and not `.blood` — shipping them as `.blood` would imply
`blood check` passes on them, and it does not.

Closing that gap is a roadmap item with a known shape: a `blood-evm` support package
declaring the types as refinements and the effects as services. Once it lands, Blood-EVM
sources become real `.blood` files that `blood check` and `blood test` accept, and the claim
on the tin becomes literally true.

## Build it

Needs Blood 0.0.26+ and Clang 16+. `solc` is only needed for `tools/verify.sh`.

```sh
curl -fsSL https://blood-lang.org/install.sh | sh
export PATH="$HOME/.blood/bin:$PATH"

git clone https://github.com/Danijel-Enoch/bloodity && cd bloodity
blood test
blood build -o bloodity
./tools/verify.sh
```

## The dialect in one page

```rust
/// A counter only its owner may bump.
namespace counter

@storage
pub struct State {
    pub count: u256
    pub owner: address
}

pub enum Error { NotOwner }

event Bumped(@indexed by: address, to: u256)

pub fn init() needs { mut Storage, Sender } {
    State.owner = Sender.addr()
}

pub fn get() -> u256 needs { Storage } {
    State.count
}

pub fn bump() needs { mut Storage, Sender } fails { NotOwner } {
    assert Sender.addr() == State.owner else .NotOwner
    State.count += 1
    emit Bumped(Sender.addr(), State.count)
}
```

| Blood-EVM | Solidity | Yul |
|---|---|---|
| `namespace counter` | `contract Counter` | `object "Counter"` |
| `@storage struct State` | state variables | sequential slots |
| `pub fn f(..)` | `function f(..) external` | a selector arm |
| `priv fn f(..)` | `function f(..) internal` | a plain function |
| `fn init()` | `constructor()` | creation code |
| `needs { }` | `pure` | no state opcodes |
| `needs { Storage }` | `view` | `sload` only |
| `needs { mut Storage }` | non-payable | `sload` + `sstore` |
| `needs { Value }` | `payable` | no `callvalue` guard |
| `fails { NotOwner }` | `revert NotOwner()` | `revert` with the selector |
| `Map<address, u256>` | `mapping(address => uint256)` | `keccak256(key . slot)` |
| `assert c` | `require(c)` | `if iszero(c) { revert }` |
| `assert c else .E` | `if (!c) revert E()` | `revert_error(selector)` |

Function names map one-to-one onto ABI names, so an ERC-20 writes `balanceOf`, not
`balance_of`.

The phases, the non-goals and the known gaps are in [ROADMAP.md](ROADMAP.md).

## Licence

MIT.
