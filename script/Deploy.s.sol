// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import {SplitSettle} from "../src/SplitSettle.sol";

/// @notice Deploy SplitSettle to Aevum testnet (chain 44005) against the real tUSD8.
/// @dev Usage (deployer key via Foundry encrypted keystore, never a raw key in files):
///   cast wallet import aevum-deployer --interactive
///   forge script script/Deploy.s.sol --rpc-url aevum --account aevum-deployer --broadcast --legacy
/// Aevum uses legacy (type 0) transactions in the official kit scripts, hence --legacy.
contract Deploy is Script {
    // tUSD8 on QDay Aevum Testnet (chain 44005), 6 decimals — from the QDay FAQ / starter-kit docs.
    address constant TUSD8 = 0x456569838f1d43009A91ebA4263147Afd7233483;

    function run() external returns (SplitSettle settle) {
        vm.startBroadcast();
        settle = new SplitSettle(TUSD8);
        vm.stopBroadcast();
    }
}
