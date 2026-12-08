// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import {SplitSettle} from "../src/SplitSettle.sol";
import {MockUSD8} from "./MockUSD8.sol";

contract SplitSettleTest is Test {
    MockUSD8 token;
    SplitSettle settle;

    address creator = address(0xC0FFEE);
    address payee = address(0xBEEF);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    uint256 constant TOTAL = 100_000000; // 100 tUSD8 (6 decimals)

    function setUp() public {
        token = new MockUSD8();
        settle = new SplitSettle(address(token));
        token.mint(alice, 1_000_000000);
        token.mint(bob, 1_000_000000);
        vm.prank(alice);
        token.approve(address(settle), type(uint256).max);
        vm.prank(bob);
        token.approve(address(settle), type(uint256).max);
    }

    function _openSplit() internal returns (uint256 id) {
        vm.prank(creator);
        id = settle.createSplit(payee, TOTAL, uint64(block.timestamp + 1 days));
    }

    function test_fullFlow_releasePaysPayee() public {
        uint256 id = _openSplit();
        vm.prank(alice);
        settle.contribute(id, 60_000000);
        vm.prank(bob);
        settle.contribute(id, 40_000000);
        assertEq(settle.remainingOf(id), 0);

        settle.release(id);
        assertEq(token.balanceOf(payee), TOTAL);
        assertEq(token.balanceOf(address(settle)), 0);
    }

    function test_contribute_cappedAtRemaining() public {
        uint256 id = _openSplit();
        vm.prank(alice);
        settle.contribute(id, 90_000000);
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSelector(SplitSettle.ExceedsRemaining.selector, 10_000000));
        settle.contribute(id, 10_000001);
    }

    function test_release_revertsWhenUnderfunded() public {
        uint256 id = _openSplit();
        vm.prank(alice);
        settle.contribute(id, 10_000000);
        vm.expectRevert(SplitSettle.NotFullyFunded.selector);
        settle.release(id);
    }

    function test_refund_afterDeadline_eachContributor() public {
        uint256 id = _openSplit();
        vm.prank(alice);
        settle.contribute(id, 30_000000);
        vm.prank(bob);
        settle.contribute(id, 20_000000);

        vm.warp(block.timestamp + 1 days + 1);
        vm.prank(alice);
        settle.refund(id);
        assertEq(token.balanceOf(alice), 1_000_000000);
        // Second contributor can still refund after the first flipped the status.
        vm.prank(bob);
        settle.refund(id);
        assertEq(token.balanceOf(bob), 1_000_000000);
        assertEq(token.balanceOf(address(settle)), 0);
    }

    function test_refund_revertsBeforeDeadline() public {
        uint256 id = _openSplit();
        vm.prank(alice);
        settle.contribute(id, 10_000000);
        vm.prank(alice);
        vm.expectRevert(SplitSettle.NotExpired.selector);
        settle.refund(id);
    }

    function test_contribute_revertsAfterDeadline() public {
        uint256 id = _openSplit();
        vm.warp(block.timestamp + 1 days);
        vm.prank(alice);
        vm.expectRevert(SplitSettle.DeadlinePassed.selector);
        settle.contribute(id, 10_000000);
    }

    function test_release_afterDeadline_fullyFundedStillPays() public {
        uint256 id = _openSplit();
        vm.prank(alice);
        settle.contribute(id, TOTAL);
        vm.warp(block.timestamp + 2 days);
        settle.release(id);
        assertEq(token.balanceOf(payee), TOTAL);
    }

    function test_refund_revertsWhenFullyFunded() public {
        uint256 id = _openSplit();
        vm.prank(alice);
        settle.contribute(id, TOTAL);
        vm.warp(block.timestamp + 1 days + 1);
        vm.prank(alice);
        vm.expectRevert(SplitSettle.NotFullyFunded.selector);
        settle.refund(id);
    }

    function test_refund_nothingToRefundForNonContributor() public {
        uint256 id = _openSplit();
        vm.prank(alice);
        settle.contribute(id, 10_000000);
        vm.warp(block.timestamp + 1 days + 1);
        vm.prank(bob);
        vm.expectRevert(SplitSettle.NothingToRefund.selector);
        settle.refund(id);
    }

    function test_createSplit_validation() public {
        vm.expectRevert(SplitSettle.ZeroAddress.selector);
        settle.createSplit(address(0), TOTAL, uint64(block.timestamp + 1 days));
        vm.expectRevert(SplitSettle.ZeroAmount.selector);
        settle.createSplit(payee, 0, uint64(block.timestamp + 1 days));
        vm.expectRevert(SplitSettle.DeadlineInPast.selector);
        settle.createSplit(payee, TOTAL, uint64(block.timestamp));
    }

    function test_unknownSplit_reverts() public {
        vm.prank(alice);
        vm.expectRevert(SplitSettle.SplitNotFound.selector);
        settle.contribute(999, 1_000000);
        vm.expectRevert(SplitSettle.SplitNotFound.selector);
        settle.remainingOf(999);
    }

    function test_payeeNameRegistry() public {
        vm.prank(payee);
        settle.registerPayeeName("Warung Senja");
        assertEq(settle.payeeNames(payee), "Warung Senja");
    }
}
