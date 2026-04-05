// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Upgrades} from "openzeppelin-foundry-upgrades/Upgrades.sol";
import {MilestoneEscrowV1} from "../src/milestoneEscrowV1.sol";

contract Receiver {
    receive() external payable {}
}

contract MilestoneV1Test is Test {
    MilestoneEscrowV1 internal m;
    address internal buyer = makeAddr("buyer");
    Receiver internal seller = new Receiver();
    uint256 internal feeBps = 100;

    uint256[] internal amounts;

    receive() external payable {}

    function setUp() public {
        amounts.push(2 ether);
        amounts.push(3 ether);
        vm.deal(buyer, 20 ether);

        address proxy = Upgrades.deployUUPSProxy(
            "milestoneEscrowV1.sol:MilestoneEscrowV1",
            abi.encodeCall(
                MilestoneEscrowV1.initialize, (address(this), buyer, address(seller), feeBps, amounts)
            )
        );
        m = MilestoneEscrowV1(payable(proxy));
    }

    function test_deposit() public {
        vm.prank(buyer);
        m.deposit{value: 5 ether}();

        assertEq(uint256(m.contractState()), uint256(MilestoneEscrowV1.ContractState.Active));
        assertEq(address(m).balance, 5 ether);
    }

    function test_depositReverts() public {
        vm.prank(buyer);
        vm.expectRevert(MilestoneEscrowV1.InvalidAmount.selector);
        m.deposit{value: 4 ether}();
    }

    function test_submit() public {
        vm.prank(buyer);
        m.deposit{value: 5 ether}();

        vm.prank(address(seller));
        m.submitMilestone(0);

        (, MilestoneEscrowV1.MilestoneStatus st0) = m.milestones(0);
        assertEq(uint256(st0), uint256(MilestoneEscrowV1.MilestoneStatus.Submitted));
    }

    function test_submitSeq() public {
        vm.prank(buyer);
        m.deposit{value: 5 ether}();

        vm.prank(address(seller));
        vm.expectRevert(MilestoneEscrowV1.SequentialRequired.selector);
        m.submitMilestone(1);
    }

    function test_approve() public {
        vm.prank(buyer);
        m.deposit{value: 5 ether}();

        vm.prank(address(seller));
        m.submitMilestone(0);

        uint256 sellerBefore = address(seller).balance;
        uint256 fee = (2 ether * feeBps) / 10000;

        vm.prank(buyer);
        m.approveMilestone(0);

        assertEq(address(seller).balance, sellerBefore + 2 ether - fee);
        (, MilestoneEscrowV1.MilestoneStatus stA) = m.milestones(0);
        assertEq(uint256(stA), uint256(MilestoneEscrowV1.MilestoneStatus.Released));
    }

    function test_flow() public {
        vm.prank(buyer);
        m.deposit{value: 5 ether}();

        vm.prank(address(seller));
        m.submitMilestone(0);
        vm.prank(buyer);
        m.approveMilestone(0);

        vm.prank(address(seller));
        m.submitMilestone(1);
        vm.prank(buyer);
        m.approveMilestone(1);

        assertEq(uint256(m.contractState()), uint256(MilestoneEscrowV1.ContractState.Complete));
        assertEq(address(m).balance, 0);
    }

    function test_refund() public {
        vm.prank(buyer);
        m.deposit{value: 5 ether}();

        uint256 buyerBefore = buyer.balance;
        m.refundBuyer();

        assertEq(buyer.balance, buyerBefore + 5 ether);
        assertEq(uint256(m.contractState()), uint256(MilestoneEscrowV1.ContractState.Refunded));
    }
}
