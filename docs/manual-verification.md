# Manual verification

Run `npm test` before the demonstration. Record actual results separately.

| Scenario | Expected result |
|---|---|
| Initial liquidity | LP shares issued with minimum liquidity locked |
| Swap A to B | A reserve rises, B reserve falls |
| Swap B to A | Reverse reserve movement |
| Minimum output too high | Revert |
| Remove liquidity | Proportional reserves returned |
| Donation | Internal reserves unchanged until sync |

Review external token calls using https://docs.soliditylang.org/en/latest/security-considerations.html. These are expected outcomes, not executed test results.
