// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Upgrades} from "openzeppelin-foundry-upgrades/Upgrades.sol";
import {MilestoneEscrowV1} from "../src/milestoneEscrowV1.sol";
import {MilestoneEscrowV2} from "../src/milestoneEscrowV2.sol";

contract ReceiverV2 {
    receive() external payable {}
}

contract MilestoneV2Test is Test {
    address internal buyer = makeAddr("buyer");
    ReceiverV2 internal seller = new ReceiverV2();
    uint256 internal feeBps = 100;

    receive() external payable {}

    function _deployV1() internal returns (address proxy) {
        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 1 ether;
        amounts[1] = 1 ether;
        vm.deal(buyer, 10 ether);

        proxy = Upgrades.deployUUPSProxy(
            "milestoneEscrowV1.sol:MilestoneEscrowV1",
            abi.encodeCall(
                MilestoneEscrowV1.initialize, (address(this), buyer, address(seller), feeBps, amounts)
            )
        );
    }

    function test_version() public {
        address proxy = _deployV1();
        Upgrades.upgradeProxy(proxy, "milestoneEscrowV2.sol:MilestoneEscrowV2", "");
        assertEq(MilestoneEscrowV2(payable(proxy)).version(), 2);
    }

    function test_releaseAfterUpgrade() public {
        address proxy = _deployV1();
        MilestoneEscrowV1 e = MilestoneEscrowV1(payable(proxy));

        vm.prank(buyer);
        e.deposit{value: 2 ether}();
        vm.prank(address(seller));
        e.submitMilestone(0);

        Upgrades.upgradeProxy(proxy, "milestoneEscrowV2.sol:MilestoneEscrowV2", "");
        MilestoneEscrowV2 e2 = MilestoneEscrowV2(payable(proxy));

        vm.prank(buyer);
        e2.approveMilestone(0);
        assertEq(uint256(e2.contractState()), uint256(MilestoneEscrowV1.ContractState.Active));
    }

    function test_upgradeReverts() public {
        address proxy = _deployV1();
        address impl = address(new MilestoneEscrowV2());
        address stranger = makeAddr("x");

        vm.prank(stranger);
        vm.expectRevert();
        MilestoneEscrowV1(payable(proxy)).upgradeToAndCall(impl, "");
    }

    function test_setDeadline() public {
        address proxy = _deployV1();
        MilestoneEscrowV1 e = MilestoneEscrowV1(payable(proxy));

        vm.prank(buyer);
        e.deposit{value: 2 ether}();

        Upgrades.upgradeProxy(proxy, "milestoneEscrowV2.sol:MilestoneEscrowV2", "");
        MilestoneEscrowV2 e2 = MilestoneEscrowV2(payable(proxy));

        uint256 deadlineBefore = e2.getMilestoneDeadline(0);
        assertEq(deadlineBefore, 0);

        vm.prank(address(e2.escrowAgent()));
        e2.setMilestoneDeadline(0, 7 days);

        uint256 deadlineAfter = e2.getMilestoneDeadline(0);
        assertTrue(deadlineAfter > block.timestamp);
    }

    function test_setDeadlineOnlyAgent() public {
        address proxy = _deployV1();
        MilestoneEscrowV1 e = MilestoneEscrowV1(payable(proxy));
        vm.prank(buyer);
        e.deposit{value: 2 ether}();

        Upgrades.upgradeProxy(proxy, "milestoneEscrowV2.sol:MilestoneEscrowV2", "");
        MilestoneEscrowV2 e2 = MilestoneEscrowV2(payable(proxy));

        vm.prank(buyer);
        vm.expectRevert();
        e2.setMilestoneDeadline(0, 7 days);
    }

    function test_rejectMilestone() public {
        address proxy = _deployV1();
        MilestoneEscrowV1 e = MilestoneEscrowV1(payable(proxy));

        vm.prank(buyer);
        e.deposit{value: 2 ether}();
        vm.prank(address(seller));
        e.submitMilestone(0);

        Upgrades.upgradeProxy(proxy, "milestoneEscrowV2.sol:MilestoneEscrowV2", "");
        MilestoneEscrowV2 e2 = MilestoneEscrowV2(payable(proxy));

        vm.prank(buyer);
        e2.rejectMilestone(0);

        (, MilestoneEscrowV1.MilestoneStatus st) = e2.milestones(0);
        assertEq(uint256(st), uint256(MilestoneEscrowV1.MilestoneStatus.Pending));
    }

    function test_rejectFailsAfterDeadline() public {
        address proxy = _deployV1();
        MilestoneEscrowV1 e = MilestoneEscrowV1(payable(proxy));

        vm.prank(buyer);
        e.deposit{value: 2 ether}();
        vm.prank(address(seller));
        e.submitMilestone(0);

        Upgrades.upgradeProxy(proxy, "milestoneEscrowV2.sol:MilestoneEscrowV2", "");
        MilestoneEscrowV2 e2 = MilestoneEscrowV2(payable(proxy));

        vm.prank(address(e2.escrowAgent()));
        e2.setMilestoneDeadline(0, 1);
        vm.warp(block.timestamp + 2 days);

        vm.prank(buyer);
        vm.expectRevert();
        e2.rejectMilestone(0);
    }
}
