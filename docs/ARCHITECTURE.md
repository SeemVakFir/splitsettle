# SplitSettle — Architecture

## Problem

Group payments ("patungan") in crypto today have no settlement layer. The usual
workarounds are: one person collects shares off-chain and forwards the total
(trust + accounting burden on that person), or everyone sends shares directly to
the merchant (no proof the full amount arrived, no refund path if it didn't,
and "any amount" payments are easy to send to the wrong target — the exact
footgun the QDay starter-kit docs warn about).

SplitSettle turns the collection itself into a smart contract: a split is a
first-class object with a payee, an exact total, and a deadline. Funds move
exactly twice — in from contributors, then either out to the payee (fully
funded) or back to each contributor (expired).

## System overview

```
 Payers ──approve + contribute──▶ ┌────────────────────┐ ──release──▶ Payee
                                  │  SplitSettle (escrow)│
 Contributors ◀──────refund────── └────────────────────┘
                    (after deadline,     │  holds tUSD8
                     underfunded only)   ▼
                              tUSD8 ERC-20 (Aevum testnet)
```

One contract, no backend, no relayer, no admin. The web UI
(`docs/index.html`, static, servable from GitHub Pages) talks to the contract
through any injected EVM wallet, and reads state over the public RPC so the
demo can be browsed without logging in.

## Components

| Component | File | Role |
| --- | --- | --- |
| Escrow contract | `src/SplitSettle.sol` | Splits, contributions, release, refunds, payee-name registry |
| Deploy script | `script/Deploy.s.sol` | Deploys against the real tUSD8 on chain 44005 (legacy txs) |
| Unit tests | `test/SplitSettle.t.sol`, `test/MockUSD8.sol` | 12 tests covering the full lifecycle and edge cases |
| Web UI | `docs/index.html` | Connect wallet, register name, create/view splits, contribute, release, refund |
| Config | `foundry.toml` | `evm_version = "shanghai"` (Aevum has no Cancun opcodes), solc 0.8.24 |

## Core workflows

### 1. Register a payee name (Confirmation of Payee)
`registerPayeeName("Warung Senja")` stores a display name for the caller's
address in the `payeeNames` registry. Before contributing, a payer looks the
payee up and sees the registered name next to the address — a lightweight
Confirmation-of-Payee check that reduces wrong-address payments. (The starter
kit notes QDay's ERC-8004 registry is not open for this challenge and suggests
keeping the mapping in the app contract, which is what SplitSettle does.)

### 2. Create a split
`createSplit(payee, totalAmount, deadline)` → returns a sequential `splitId`
(starting at 1). Validates: non-zero payee, non-zero amount, deadline in the
future. Emits `SplitCreated`.

### 3. Contribute
`contribute(splitId, amount)` pulls tUSD8 via `transferFrom` (caller approves
first — the UI does approve + contribute in one flow). Contributions are
**capped at the remaining amount**: `amount > remaining` reverts with
`ExceedsRemaining(remaining)`, so a split can never be over-funded and never
accepts a payment keyed to the wrong target. Contributing after the deadline
reverts with `DeadlinePassed`.

### 4. Release
`release(splitId)` — callable by anyone once `funded == totalAmount`. Pays the
full total to the named payee in a single transfer and flips the split to
`Released`. Works before **or after** the deadline: a fully funded split always
settles to the payee.

### 5. Refund
`refund(splitId)` — after the deadline, if the split is underfunded, each
contributor withdraws exactly their own recorded contribution. The first call
flips the split to `Expired`; later contributors refund from the `Expired`
state (a regression test covers this: an early version blocked later refunds).
Fully funded splits revert in `refund` — they must use `release`.

## State machine

```
            createSplit
                 │
                 ▼
              ┌──────┐   funded == total, release()    ┌──────────┐
              │ Open │ ───────────────────────────────▶│ Released │
              └──────┘                                  └──────────┘
                 │
                 │ deadline passed, funded < total, first refund()
                 ▼
              ┌─────────┐   remaining contributors refund() one by one
              │ Expired │ ────────────────────────────▶ (funds drained)
              └─────────┘
```

## Safety & trust properties

- **Two-exit invariant:** escrowed funds can only ever go to the named payee
  (full funding) or back to their contributor (post-deadline, underfunded).
  There is no third destination.
- **No privileged roles:** no owner, no admin key, no pause, no upgrade proxy,
  no fee skim. The deployer has no power after deployment.
- **Exact-amount capping** removes overpayment and wrong-target dust payments.
- **Checks-effects-interactions** in `refund` (contribution zeroed before the
  transfer out); `contribute` records the contribution before pulling funds and
  reverts the whole call if the transfer fails.
- **Deadline semantics are explicit:** contributions stop at the deadline;
  release of a fully funded split never expires; refunds open exactly at the
  deadline and only for underfunded splits.

## Platform integration (Aevum testnet)

- Chain ID **44005**, RPC `https://rpc-test.qday.info`, explorer
  `https://explorer-test.qday.info`.
- **Shanghai EVM only** — the contract and build config avoid Cancun opcodes
  (no transient storage, no MCOPY); Foundry is pinned to
  `evm_version = "shanghai"`, solc 0.8.24.
- Settlement token is the real **tUSD8** (`0x456569838f1d43009A91ebA4263147Afd7233483`,
  ERC-20, 6 decimals). Deployment uses legacy (type 0) transactions, matching
  the official kit's scripts.
- All payment traffic (create/contribute/release/refund settlements) happens
  on Aevum, which is what the challenge judges.

## Testing

`forge test` — 12 tests, all passing (solc 0.8.24, Foundry 1.10.1):

- full lifecycle: two contributors fund a split, release pays the payee exactly,
  escrow ends empty;
- contribution cap at the remaining amount (`ExceedsRemaining`);
- release reverts while underfunded; release still works after the deadline
  once fully funded;
- refunds after the deadline return each contributor's full share, including a
  second contributor refunding after the first flipped the state to `Expired`;
- refund reverts before the deadline, for fully funded splits, and for
  non-contributors;
- contribute reverts after the deadline; unknown split IDs revert;
- `createSplit` input validation (zero address / zero amount / past deadline);
- payee-name registry round-trip.
