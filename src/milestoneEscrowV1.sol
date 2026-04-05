// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";

/// @title MilestoneEscrowV1
/// @notice Buyer deposits the sum of all milestones; seller submits each milestone; buyer approves to release that slice (minus fee).
contract MilestoneEscrowV1 is Initializable, OwnableUpgradeable, UUPSUpgradeable {
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    enum MilestoneStatus {
        Pending,
        Submitted,
        Released
    }

    enum ContractState {
        AwaitingPayment,
        Active,
        Complete,
        Refunded
    }

    struct Milestone {
        uint256 amount;
        MilestoneStatus status;
    }

    address public buyer;
    address public seller;
    address public escrowAgent;
    uint256 public escrowFeeBps;
    uint256 public totalExpected;

    Milestone[] public milestones;
    ContractState public contractState;

    event Deposited(address indexed buyer, uint256 total, uint256 milestoneCount);
    event MilestoneSubmitted(uint256 indexed index, address indexed seller);
    event MilestoneReleased(uint256 indexed index, uint256 toSeller, uint256 fee);
    event Refunded(address indexed buyer, uint256 amount);

    error Unauthorized();
    error InvalidState();
    error InvalidAmount();
    error TransferFailed();
    error BadIndex();
    error NotSubmitted();
    error SequentialRequired();

    modifier onlyEscrowAgent() {
        if (msg.sender != escrowAgent) revert Unauthorized();
        _;
    }

    modifier onlyBuyer() {
        if (msg.sender != buyer) revert Unauthorized();
        _;
    }

    modifier onlySeller() {
        if (msg.sender != seller) revert Unauthorized();
        _;
    }

    modifier inContractState(ContractState s) {
        if (contractState != s) revert InvalidState();
        _;
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

    /// @param amounts Wei amount for each milestone; deposit must equal the sum
    function initialize(
        address initialOwner,
        address _buyer,
        address _seller,
        uint256 _escrowFeeBps,
        uint256[] calldata amounts
    ) public initializer {
        __Ownable_init(initialOwner);

        require(_buyer != address(0) && _seller != address(0), "bad addr");
        require(_buyer != _seller, "same party");
        require(_escrowFeeBps <= 1000, "fee high");
        require(amounts.length > 0, "no milestones");

        uint256 sum;
        for (uint256 i = 0; i < amounts.length; i++) {
            require(amounts[i] > 0, "zero amt");
            sum += amounts[i];
            milestones.push(Milestone({amount: amounts[i], status: MilestoneStatus.Pending}));
        }

        buyer = _buyer;
        seller = _seller;
        escrowAgent = msg.sender;
        escrowFeeBps = _escrowFeeBps;
        totalExpected = sum;
    }

    function milestoneCount() external view returns (uint256) {
        return milestones.length;
    }

    function deposit() external payable onlyBuyer inContractState(ContractState.AwaitingPayment) {
        if (msg.value != totalExpected) revert InvalidAmount();
        contractState = ContractState.Active;
        emit Deposited(buyer, msg.value, milestones.length);
    }

    /// @notice Seller marks a milestone ready for buyer approval (sequential: prior milestone must be released first).
    function submitMilestone(uint256 index) external onlySeller inContractState(ContractState.Active) {
        if (index >= milestones.length) revert BadIndex();
        Milestone storage m = milestones[index];
        if (m.status != MilestoneStatus.Pending) revert InvalidState();
        if (index > 0 && milestones[index - 1].status != MilestoneStatus.Released) revert SequentialRequired();

        m.status = MilestoneStatus.Submitted;
        emit MilestoneSubmitted(index, seller);
    }

    /// @notice Buyer releases funds for one submitted milestone.
    function approveMilestone(uint256 index) external onlyBuyer inContractState(ContractState.Active) {
        if (index >= milestones.length) revert BadIndex();
        Milestone storage m = milestones[index];
        if (m.status != MilestoneStatus.Submitted) revert NotSubmitted();

        uint256 amount = m.amount;
        uint256 fee = (amount * escrowFeeBps) / 10000;
        uint256 toSeller = amount - fee;

        m.status = MilestoneStatus.Released;

        if (_allReleased()) {
            contractState = ContractState.Complete;
        }

        (bool okSeller,) = payable(seller).call{value: toSeller}("");
        if (!okSeller) revert TransferFailed();

        if (fee > 0) {
            (bool okAgent,) = payable(escrowAgent).call{value: fee}("");
            if (!okAgent) revert TransferFailed();
        }

        emit MilestoneReleased(index, toSeller, fee);
    }

    function _allReleased() internal view returns (bool) {
        for (uint256 i = 0; i < milestones.length; i++) {
            if (milestones[i].status != MilestoneStatus.Released) return false;
        }
        return true;
    }

    /// @notice Agent can refund whatever remains (e.g. cancelled project) while still active.
    function refundBuyer() external onlyEscrowAgent inContractState(ContractState.Active) {
        uint256 bal = address(this).balance;
        contractState = ContractState.Refunded;

        (bool ok,) = payable(buyer).call{value: bal}("");
        if (!ok) revert TransferFailed();

        emit Refunded(buyer, bal);
    }

    receive() external payable {
        revert("use deposit");
    }
}
