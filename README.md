# SplitSettle — split the bill, settle on-chain

**Aevum Builder Challenge #1 (QDay) submission.** Contract and UI are complete
and unit-tested; the only fields pending are the ones that exist only after the
testnet deployment (contract address, demo tx hashes), marked _TBD_ below.

SplitSettle is a group split-payment escrow for the **tUSD8** stablecoin on
**QDay Aevum Testnet (chain 44005)**. One person opens a split for a bill — a group
dinner, a shared subscription, a team purchase — naming the payee and the total.
Everyone chips in their share in tUSD8. The money sits in escrow and is released
to the payee only when the split is fully funded. If the deadline passes
underfunded, every contributor takes their money back. No admin key, no fees,
no custodian.

## The problem

Splitting a bill with crypto today means trusting one person to collect off-chain
and forward the total — or sending shares straight to a merchant address with no
guarantee the full amount ever arrives, and no clean refund path when it doesn't.
SplitSettle makes the collection itself the contract: funds move exactly twice —
in from contributors, then either out to the payee (fully funded) or back to the
contributors (expired).

## How it works

1. **Register your name** — a payee calls `registerPayeeName("Warung Senja")` so
   payers see a human name for the address they're funding (Confirmation of Payee;
   QDay's ERC-8004 registry is not open for this challenge, so the mapping lives
   in this contract, as the starter-kit docs recommend).
2. **Open a split** — `createSplit(payee, totalAmount, deadline)`.
3. **Contribute** — anyone approves tUSD8 and calls `contribute(splitId, amount)`.
   Contributions are capped at the amount still needed, so a split can never be
   over-funded or "paid" with a dust amount against the wrong target.
4. **Release** — once fully funded, anyone calls `release(splitId)` and the full
   total goes to the payee in one transfer.
5. **Refund** — if the deadline passes underfunded, each contributor calls
   `refund(splitId)` and withdraws their full share.

## How this maps to the judging criteria

| Criterion (points) | What SplitSettle does |
| --- | --- |
| Innovation & originality (20) | Escrowed group settlement with automatic refund paths — not another single-payer checkout. Splits, deadlines and refunds are native to the contract. |
| User experience & presentation (15) | One contract, four verbs (register, create, contribute, release/refund), plus a static web UI (`docs/index.html`) that renders each split with a funding progress bar, the payee's registered name, and explorer links for every transaction. Browsing works read-only, no login. |
| Technical quality & platform integration (15) | Single-purpose Solidity 0.8 contract, Shanghai EVM target (Aevum has no Cancun opcodes), legacy transactions, deployed against the real tUSD8 on chain 44005. 12 Foundry unit tests cover the full lifecycle and edge cases (see below). |
| Real-world utility (15) | Bill splitting / group buying ("patungan") is an everyday payment pattern in Indonesia and everywhere else; the same contract covers shared subscriptions, team purchases and group gifts. |
| Safety, trust & controls (15) | Funds can only ever reach the named payee (on full funding) or return to their contributor (after expiry). No owner, no upgrade, no fee skim. Exact-amount capping removes the dust-payment footgun the official kit warns about. Confirmation-of-Payee name registry reduces wrong-address payments. |
| Documentation (10) | This README + [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md): problem, architecture diagram, state machine, core workflows, safety properties, tech used. |
| Demo (10) | Static UI in `docs/` (GitHub Pages-ready) walking register → create → contribute → release/refund against the live testnet deployment, with explorer links for every transaction. Live URL: _TBD after deployment_. |

## Try the demo

The UI is a single static page: `docs/index.html` (also served from GitHub Pages
once the repo is published). It needs no build step and no login to browse:

1. Open the page — recent splits load read-only over the public RPC.
2. If the contract address is not pre-filled, paste the deployed SplitSettle
   address under “Contract settings” (or open the page with `?contract=0x…`).
3. Connect any EVM wallet — the page adds/switches to Aevum testnet
   (chain 44005) for you. Get tQDAY + tUSD8 from https://faucet.qday.info or the
   QDay Discord `/faucet`.
4. Walk the flow: register a payee name → create a split → contribute from a
   second wallet → release; then create a second split, underfund it, and
   refund after its deadline.

## Tests

```bash
forge test
```

Verified 8 Dec 2026 with Foundry 1.10.1 / solc 0.8.24 — **12 passed, 0 failed**:
full lifecycle (create → 2 contributors → release pays the payee exactly),
contribution cap at the remaining amount, release reverts underfunded, release
still pays after the deadline once fully funded, per-contributor refunds after
expiry (including a second refund after the state flipped to `Expired`),
refund reverts before the deadline / when fully funded / for non-contributors,
contribute reverts after the deadline, unknown-split reverts, `createSplit`
input validation, and the payee-name registry.

## Network & contracts

| Item | Value |
| --- | --- |
| Network | QDay Aevum Testnet, chain ID `44005` |
| RPC | `https://rpc-test.qday.info` |
| Explorer | https://explorer-test.qday.info |
| tUSD8 | `0x456569838f1d43009A91ebA4263147Afd7233483` (ERC-20, 6 decimals) |
| SplitSettle | _TBD after deployment — explorer verification is not available yet, so the deployed address + exact commit hash will be listed here, per the starter-kit guidance_ |

## Run it locally

Requires Foundry (`foundryup`) — see https://book.getfoundry.sh.

```bash
forge install   # fetch forge-std into lib/
forge build     # compiles with evm_version = "shanghai" (Aevum-safe)
forge test      # unit tests against a local MockUSD8
```

Deploy to Aevum testnet (test wallet only, key via encrypted keystore):

```bash
cast wallet import aevum-deployer --interactive
forge script script/Deploy.s.sol --rpc-url aevum --account aevum-deployer --broadcast --legacy
```

Get test tokens from https://faucet.qday.info or the QDay Discord `/faucet`
(1 tQDAY + 5 tUSD8). Never commit a private key or `.env` file.

## Tech

Solidity 0.8.24 · Foundry · tUSD8 (ERC-20) · QDay Aevum Testnet (Shanghai EVM) ·
static web UI (vanilla JS + ethers.js v6, no build step)

## Credits & license

MIT (see `LICENSE`). Built for the Aevum Builder Challenge #1. The challenge
starter kit by QDay (MIT) informed the network configuration and deployment
approach: https://github.com/qday-io/aevum-starter-kit
