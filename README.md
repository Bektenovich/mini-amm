# Mini-AMM
A single-pair ERC-20 constant-product exchange inspired by Uniswap V2. Unlike Uniswap V2, it has no factory, router, flash swaps or price oracle.

## Formula
Let x and y be input and output reserves, d the input and q the output.
1. k = x * y
2. Effective input = d * 997 / 1000
3. (x + effective input) * (y - q) = x * y
4. y - q = x * y / (x + effective input)
5. q = y * effective input / (x + effective input)
6. q = floor(d * 997 * y / (x * 1000 + d * 997))

The full input enters reserves; the fee remains with liquidity providers.

## Price impact
Example with equal reserves of 1,000,000 base units, independently starting each trade:

| Input | Output (approx.) | Average output per input |
|---:|---:|---:|
| 1,000 | 996 | 0.996 |
| 10,000 | 9,871 | 0.9871 |
| 100,000 | 90,661 | 0.9066 |
| 500,000 | 332,665 | 0.6653 |

```mermaid
xychart-beta
    title "Average execution rate versus trade size"
    x-axis ["1k", "10k", "100k", "500k"]
    y-axis "Output per input" 0 --> 1
    line [0.996, 0.9871, 0.9066, 0.6653]
```

## Security
- Slippage: minimum shares and output thresholds revert unfavorable transactions.
- Reentrancy: nonReentrant guards all pool mutations; reserves change before outgoing transfers.
- Share inflation: 1,000 initial LP units are permanently locked at DEAD, reducing first-depositor manipulation.
- Internal reserve accounting isolates unsolicited donations until explicit sync. Anyone can skim surplus.
- SafeERC20 handles standard token transfers; integer rounding favors the pool.

## Limitations
No fee-on-transfer or rebasing tokens, no oracle, no flash swaps, no sandwich protection beyond minimum output, no independent audit. Extreme uint256 inputs can revert on checked arithmetic. Explicit sync can change prices; do not use spot prices as an oracle.

## Run
Node.js 22: npm install, npm test, npm run coverage.
Tests cover liquidity, both swap directions, slippage, donations, inverse quotes and randomized invariants. Actual execution and coverage are not yet verified. No Sepolia deployment is claimed.

## Additional verification
Run `node examples/reference-calculations.cjs` to check the standalone mathematical reference model. This does not execute the Solidity contract or replace the contract test suite. See [manual verification checklist](docs/manual-verification.md) for demonstration scenarios.
