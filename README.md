# Bloodity

**A transpiler, written in [Blood](https://blood-lang.org), that compiles Blood straight to Solidity or Yul.**

[Roadmap](ROADMAP.md) · [Website](https://danijel-enoch.github.io/bloodity/) · [Blood](https://github.com/anomalyco/blood)

> [!WARNING]
> Pre-alpha. The lowering is unaudited and incomplete. Do not deploy its output.

Bloodity reads a `.blood` file written in **Blood-EVM** — a strict subset of Blood that
the real Blood compiler still checks — and emits either Solidity or Yul.

```sh
bloodity build examples/counter.blood --target sol
bloodity build examples/counter.blood --target yul
```

The point is not that Blood is a nicer syntax for Solidity. The point is that Blood
already tracks, at compile time, the two things Solidity makes you track by hand:

- **Effects.** A Blood function declares the services it touches in `needs { .. }`.
  That clause *is* `pure` / `view` / `payable`, derived rather than annotated — and
  verified, so a `view` function that would emit an `sstore` is a transpiler bug
  caught in the compiler, not an audit finding.
- **Ownership.** Blood checks aliasing with no garbage collector and no lifetimes.
  That check is what `storage` vs `memory` vs `calldata` is approximating, so the
  pointer location is derived too.

Anything outside the subset is a hard error with a byte span. Bloodity never silently
mistranslates.

## Build it

Needs Blood 0.0.26+ and Clang 16+.

```sh
curl -fsSL https://blood-lang.org/install.sh | sh
export PATH="$HOME/.blood/bin:$PATH"

git clone https://github.com/Danijel-Enoch/bloodity && cd bloodity
blood test
blood build -o bloodity
```

## The mapping, in one table

| Blood | Solidity |
|---|---|
| `namespace token` | `contract Token` |
| `@storage struct State { .. }` | state variables |
| `pub fn f(..)` | `function f(..) external` |
| `priv fn f(..)` | `function f(..) internal` |
| `needs { }` | `pure` |
| `needs { Storage }` | `view` |
| `needs { mut Storage }` | non-payable |
| `fails { Frozen }` | `revert Frozen()` |
| `Map<address, u256>` | `mapping(address => uint256)` |
| `assert c` | `require(c)` |

The full table, the phases and the non-goals are in [ROADMAP.md](ROADMAP.md).

## Licence

MIT.
