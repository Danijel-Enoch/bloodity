This is a Blood package (`package.blood` + `.blood` files) implementing **Bloodity**, a
transpiler from Blood-EVM to Solidity and Yul.

- Run `blood guide` for syntax and laws, `blood guide std` for typed stdlib signatures.
- Inner loop: edit, then `blood test`. Finish gate: `blood check` and `blood lint`.
- `blood build -o bloodity` produces the CLI; `./tools/verify.sh` compiles every example
  with `solc` through both backends and checks the two ABIs match.

`examples/*.bevm` are **Blood-EVM** sources, not Blood modules: they use `event`, `u256`,
`address` and the `Storage` / `Sender` / `Block` effects, none of which the Blood compiler
knows yet. The `.bevm` extension keeps them out of `blood check`. See ROADMAP.md v0.3 for
the support package that will make them real `.blood` files.
