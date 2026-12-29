#!/bin/sh
# Compile every example with solc, through both backends, and check the two agree.
#
# This is the claim Bloodity has to earn: the Solidity and the Yul lowered from one source
# must expose the same ABI. A selector that appears in one and not the other is a silent
# divergence no unit test on the emitters would catch.
set -eu

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
out=${TMPDIR:-/tmp}/bloodity-verify.$$
mkdir -p "$out"
trap 'rm -rf "$out"' EXIT

if ! command -v solc >/dev/null 2>&1; then
    echo "verify: solc not found on PATH" >&2
    exit 127
fi

bloodity=${BLOODITY:-$root/bloodity}
if [ ! -x "$bloodity" ]; then
    echo "verify: no bloodity binary at $bloodity; run 'blood build -o bloodity'" >&2
    exit 127
fi

echo "solc:     $(solc --version | tail -1)"
echo "bloodity: $("$bloodity" version)"

status=0
for src in "$root"/examples/*.bevm; do
    name=$(basename "$src" .bevm)
    printf '\n== %s ==\n' "$name"

    "$bloodity" build "$src" --target sol -o "$out/$name.sol"
    "$bloodity" build "$src" --target yul -o "$out/$name.yul"

    if solc --bin "$out/$name.sol" >"$out/$name.sol.log" 2>&1; then
        echo "  solc --bin            ok"
    else
        echo "  solc --bin            FAILED"; sed 's/^/    /' "$out/$name.sol.log"; status=1
    fi

    if solc --strict-assembly --bin "$out/$name.yul" >"$out/$name.yul.log" 2>&1; then
        echo "  solc --strict-assembly ok"
    else
        echo "  solc --strict-assembly FAILED"; sed 's/^/    /' "$out/$name.yul.log"; status=1
    fi

    # Function selectors Solidity exposes, against the arms the Yul dispatcher answers.
    solc --hashes "$out/$name.sol" 2>/dev/null \
        | awk '/^Function signatures:/{f=1;next} /^$/{f=0} f' \
        | sed 's/: / /' | sort > "$out/$name.sol.sel"
    grep -oE 'case 0x[0-9a-f]{8} \{ // .*' "$out/$name.yul" \
        | sed 's/case 0x//;s/ { \/\/ / /' | sort > "$out/$name.yul.sel"

    if diff -u "$out/$name.sol.sel" "$out/$name.yul.sel" > "$out/$name.sel.diff"; then
        echo "  ABI parity            ok ($(wc -l < "$out/$name.sol.sel" | tr -d ' ') functions)"
    else
        echo "  ABI parity            FAILED"; sed 's/^/    /' "$out/$name.sel.diff"; status=1
    fi

    # Every error and event selector Solidity declares must be reachable in the Yul.
    solc --hashes "$out/$name.sol" 2>/dev/null \
        | awk '/^(Error|Event) signatures:/{f=1;next} /^$/{f=0} f' \
        | cut -d: -f1 | sort -u > "$out/$name.sol.ev"
    { grep -oE 'revert_error\(0x[0-9a-f]{8}\)' "$out/$name.yul" | sed 's/revert_error(0x//;s/)//'
      grep -oE 'log[0-9]\(m, 0x[0-9a-f]+, 0x[0-9a-f]{64}' "$out/$name.yul" | grep -oE '[0-9a-f]{64}$'
    } | sort -u > "$out/$name.yul.ev"

    if missing=$(comm -23 "$out/$name.sol.ev" "$out/$name.yul.ev") && [ -z "$missing" ]; then
        echo "  error/event parity    ok"
    else
        echo "  error/event parity    FAILED (missing from Yul: $(echo "$missing" | tr '\n' ' '))"
        status=1
    fi
done

printf '\n'
if [ "$status" -eq 0 ]; then echo "verify: all examples pass"; else echo "verify: FAILED"; fi
exit "$status"
