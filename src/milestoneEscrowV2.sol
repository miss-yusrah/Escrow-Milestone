// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {MilestoneEscrowV1} from "./milestoneEscrowV1.sol";

/// @custom:oz-upgrades-from MilestoneEscrowV1
contract MilestoneEscrowV2 is MilestoneEscrowV1 {
    
    mapping(uint256 => uint256) public milestoneDeadlines;

    event MilestoneRejected(uint256 indexed index, address indexed buyer);
    event DeadlineSet(uint256 indexed index, uint256 deadline);

    error DeadlinePassed();

    function version() external pure returns (uint256) {
        return 2;
    }

    function setMilestoneDeadline(uint256 index, uint256 deadlineDays)
        external
        onlyEscrowAgent
        inContractState(ContractState.Active)
    {
        require(index < milestones.length, "bad index");
        milestoneDeadlines[index] = block.timestamp + (deadlineDays * 1 days);
        emit DeadlineSet(index, milestoneDeadlines[index]);
    }

    function rejectMilestone(uint256 index)
        external
        onlyBuyer
        inContractState(ContractState.Active)
    {
        if (index >= milestones.length) revert BadIndex();
        Milestone storage m = milestones[index];
        if (m.status != MilestoneStatus.Submitted) revert NotSubmitted();

        if (milestoneDeadlines[index] != 0 && block.timestamp > milestoneDeadlines[index]) {
            revert DeadlinePassed();
        }

        m.status = MilestoneStatus.Pending;
        emit MilestoneRejected(index, buyer);
    }

    function getMilestoneDeadline(uint256 index) external view returns (uint256) {
        return milestoneDeadlines[index];
    }
}
