# Milestone Escrow (UUPS)

Foundry project: **multi-step escrow** where the buyer deposits the **sum of all milestone amounts**, the seller **submits** milestones in order, and the buyer **approves** each to release that slice (minus a basis-point fee to the agent). Uses **OpenZeppelin** upgradeable contracts and **openzeppelin-foundry-upgrades** for proxy deploys and upgrade checks.

## Flow

1. Deploy proxy + `initialize(owner, buyer, seller, feeBps, amounts[])`.
2. Buyer calls `deposit()` once with `msg.value == sum(amounts)`.
3. Seller calls `submitMilestone(i)`; milestone `i > 0` only after `i - 1` is released.
4. Buyer calls `approveMilestone(i)` to pay seller + fee; when all milestones are released, state is **Complete**.
5. Agent may `refundBuyer()` while **Active** (e.g. cancelled work), sending the remaining balance back.

`MilestoneEscrowV2` adds `version()` (no new storage).

## Commands

```bash
forge build
forge test
```

Upgrade validation needs a full compile if you see build-info errors: `forge clean && forge build && forge test`.

## Files

| File | Role |
|------|------|
| `src/milestoneEscrowV1.sol` | Implementation + `initialize` |
| `src/milestoneEscrowV2.sol` | Upgrade target (`@custom:oz-upgrades-from`) |
| `test/milestoneV1.t.sol` | Flow + refund tests |
| `test/milestoneV2.t.sol` | Upgrade + version + access control |

## Links

- [Foundry Book](https://book.getfoundry.sh/)
- [OpenZeppelin Upgrades (Foundry)](https://docs.openzeppelin.com/upgrades-plugins/foundry-upgrades)
