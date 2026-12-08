# SplitSettle — split the bill, settle on-chain

**Aevum Builder Challenge #1 (QDay) submission.** Contract and UI are complete
and unit-tested, and the contract is **deployed live on Aevum testnet** — address,
demo transaction hashes and the exact source commit are listed under
[Network & contracts](#network--contracts) below.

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
| Demo (10) | Static UI in `docs/` (GitHub Pages-ready) walking register → create → contribute → release/refund against the live testnet deployment, with explorer links for every transaction. Live URL: https://seemvakfir.github.io/splitsettle/?contract=0xD53C250963F3FBDBd06F55F909ACd2e11C6c8fd7 |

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
| SplitSettle | [`0xD53C250963F3FBDBd06F55F909ACd2e11C6c8fd7`](https://explorer-test.qday.info/address/0xD53C250963F3FBDBd06F55F909ACd2e11C6c8fd7) — deployed from source commit [`82b7c8a`](https://github.com/SeemVakFir/splitsettle/commit/82b7c8a) (explorer source verification is not available yet, per the starter-kit guidance) |
| Live demo UI | https://seemvakfir.github.io/splitsettle/?contract=0xD53C250963F3FBDBd06F55F909ACd2e11C6c8fd7 |
| Deployer (test-only) | `0xc37294b8dBc5592D7Ec9f70f18f5d4ce07868a2e` |
| Demo wallet #2 (payee) | `0xc6Ce74C3a694f4bF5eDB62F1E265F76B14CdA0F4` |

### Live demo transactions (8 Dec 2026)

| Step | Transaction |
| --- | --- |
| Deploy SplitSettle | [`0xeeb222…cf00f0`](https://explorer-test.qday.info/tx/0xeeb222399e1fb5fd7616f1afe1eccdf9ce7eff8a16761f6d4aeff86f8fcf00f0) |
| Fund demo wallet #2 — 0.05 tQDAY (gas) | [`0x0e3558…524795`](https://explorer-test.qday.info/tx/0x0e3558ce761ee0532d5f15b02c949d70f677e0ab20d23493f33ba47ef0524795) |
| Fund demo wallet #2 — 2 tUSD8 | [`0x9437d2…f69232`](https://explorer-test.qday.info/tx/0x9437d2207d833461bdd54288aa89df7cdaae834512240dd5f5549b8384f69232) |
| Register payee name `"arum"` (deployer) | [`0xc97af6…c7357c`](https://explorer-test.qday.info/tx/0xc97af604a531c7a74cf676b6ca69277fa7fe50074afa5228017b6abfa5c7357c) |
| Split #1 created — 3 tUSD8, payee = wallet #2, deadline 10 Dec 2026 | [`0x4161ce…03785f`](https://explorer-test.qday.info/tx/0x4161ce114ebf9b4750743a3546e34cc57cd5eb6b50fa8e6a5381a89b0b03785f) |
| Split #1 approve 2 tUSD8 | [`0xb36f26…dc7b80`](https://explorer-test.qday.info/tx/0xb36f26866b0d59a599c107f605b6bcefbd965efacc3f34f3f9404b1b2adc7b80) |
| Split #1 contribute 2 tUSD8 (deployer) — 1 tUSD8 remaining | [`0xd105f0…6951caf`](https://explorer-test.qday.info/tx/0xd105f021ae477503dbab3ee32eef79af57af5e15ef1efe6e460488acd6951caf) |
| Split #2 created — 1 tUSD8, ~10-minute deadline (refund demo) | [`0x21f12d…ef17b72`](https://explorer-test.qday.info/tx/0x21f12dfdf4897e5bc4a299cb88648a8a8513e6530164a0826e355b564ef17b72) |
| Split #2 approve 0.4 tUSD8 | [`0x8b2899…fbc524`](https://explorer-test.qday.info/tx/0x8b28995b747dadf1c58d8410a9fb7f9de88a7db72326e76c17cd5e9e9cfbc524) |
| Split #2 contribute 0.4 tUSD8 (deployer) | [`0xf43ae5…83c703`](https://explorer-test.qday.info/tx/0xf43ae58eaad2bd63068548de333c6e186da0ab653f58c70ae85594b74983c703) |
| Split #2 refund after deadline — 0.4 tUSD8 back to deployer, split `Expired` | [`0x241a1b…2359f9`](https://explorer-test.qday.info/tx/0x241a1b5a54241cb64c20eb458eab21346d602d3e2245ac414e074dda072359f9) |
| Split #1 approve final 1 tUSD8 (deployer) | [`0x4cf0dc…cb0169`](https://explorer-test.qday.info/tx/0x4cf0dc752774576ea9749f942abe85ad3be8a62eb7381a291707a2f815cb0169) |
| Split #1 contribute final 1 tUSD8 (deployer) — fully funded 3/3 | [`0x7fbe04…a81720`](https://explorer-test.qday.info/tx/0x7fbe042f4afcf3a84226a1b66d1a0d855750621f6fddc9a8ae23110d0ca81720) |
| Split #1 release — 3 tUSD8 paid to wallet #2 (payee), split `Released` | [`0xf87373…cb955c`](https://explorer-test.qday.info/tx/0xf87373be323d9860178684d0162951900b2a8761e2f2f7b5a30d885a16cb955c) |

Note on the Split #1 completion: the final 1 tUSD8 was originally meant to be
contributed by wallet #2 through the web UI, but that wallet's MetaMask write
path failed on this chain after repeated attempts (its on-chain nonce stayed 0 —
no transaction ever left the wallet). The deployer therefore completed the
funding instead; the release still paid the full 3 tUSD8 to wallet #2 as payee,
exactly as the contract prescribes.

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
