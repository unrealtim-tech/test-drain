// SPDX-License-Identifier: MIT
pragma solidity ^0.8.31;

import {Test, console} from "forge-std/Test.sol";
import {FixedVulnerable} from "../src/FixedVulnerable.sol";
import {VulnerableAttacker} from "../src/VulnerableAttacker.sol";

contract FixedVulnerableTest is Test {
    FixedVulnerable vault;
    VulnerableAttacker attackContract;

    address attacker = makeAddr("attacker");
    address shogo = makeAddr("shogo");

    uint256 constant ATTACK_STAKE = 1 ether;
    uint256 constant SHOGO_DEPOSIT = 2 ether;

    function setUp() public {
        vault = new FixedVulnerable();

        vm.deal(attacker, ATTACK_STAKE);
        vm.deal(shogo, SHOGO_DEPOSIT);

        vm.prank(attacker);
        attackContract = new VulnerableAttacker(address(vault));
    }

    function test_attack_isBlocked() public {
        vm.prank(shogo);
        vault.deposit{value: SHOGO_DEPOSIT}();

        vm.prank(attacker);
        attackContract.depositValue{value: ATTACK_STAKE}();

        uint256 vaultBefore = address(vault).balance;
        console.log("Vault balance before attack:", vaultBefore / 1e18, "ETH");

        vm.prank(attacker);
        vm.expectRevert("Transfer failed");
        attackContract.attack(ATTACK_STAKE);

        uint256 vaultAfter = address(vault).balance;
        console.log("Vault balance after attack:", vaultAfter / 1e18, "ETH");

        assertEq(
            vaultAfter,
            vaultBefore,
            "Vault balance must be unchanged after blocked attack"
        );
        assertEq(
            vault.balances(address(attackContract)),
            ATTACK_STAKE,
            "Attacker ledger must be restored (tx reverted)"
        );
    }

    function test_victimsCanWithdrawAfterFailedAttack() public {
        vm.prank(shogo);
        vault.deposit{value: SHOGO_DEPOSIT}();

        vm.prank(attacker);
        attackContract.depositValue{value: ATTACK_STAKE}();

        vm.prank(attacker);
        vm.expectRevert("Transfer failed");
        attackContract.attack(ATTACK_STAKE);

        console.log(
            "Vault after failed attack:",
            address(vault).balance / 1e18,
            "ETH"
        );
        console.log(
            "Shogo's ledger balance:",
            vault.balances(shogo) / 1e18,
            "ETH"
        );

        assertEq(
            address(vault).balance,
            SHOGO_DEPOSIT + ATTACK_STAKE,
            "All ETH still in vault"
        );

        vm.prank(shogo);
        vault.withdraw(SHOGO_DEPOSIT);

        assertEq(
            address(shogo).balance,
            SHOGO_DEPOSIT,
            "Shogo recovered her funds"
        );
        assertEq(vault.balances(shogo), 0, "Shogo ledger cleared");
        assertEq(
            address(vault).balance,
            ATTACK_STAKE,
            "Only attacker stake remains in vault"
        );

        console.log(
            "Shogo balance after withdrawal:",
            address(shogo).balance / 1e18,
            "ETH"
        );
    }

    function test_normalDepositAndWithdraw() public {
        vm.prank(shogo);
        vault.deposit{value: SHOGO_DEPOSIT}();

        assertEq(
            vault.balances(shogo),
            SHOGO_DEPOSIT,
            "Deposit recorded in ledger"
        );
        assertEq(
            address(vault).balance,
            SHOGO_DEPOSIT,
            "Vault holds deposited ETH"
        );

        vm.prank(shogo);
        vault.withdraw(SHOGO_DEPOSIT);

        assertEq(vault.balances(shogo), 0, "Ledger cleared after withdrawal");
        assertEq(
            address(shogo).balance,
            SHOGO_DEPOSIT,
            "ETH returned to depositor"
        );
        assertEq(address(vault).balance, 0, "Vault emptied after withdrawal");
    }

    function test_partialWithdrawal() public {
        vm.prank(shogo);
        vault.deposit{value: SHOGO_DEPOSIT}();

        uint256 half = SHOGO_DEPOSIT / 2;

        vm.prank(shogo);
        vault.withdraw(half);

        assertEq(vault.balances(shogo), half, "Remaining balance correct");
        assertEq(address(shogo).balance, half, "Withdrawn amount received");
        assertEq(address(vault).balance, half, "Vault holds remainder");
    }

    function test_withdrawMoreThanBalance_reverts() public {
        vm.prank(shogo);
        vault.deposit{value: SHOGO_DEPOSIT}();

        vm.prank(shogo);
        vm.expectRevert("Insufficient balance");
        vault.withdraw(SHOGO_DEPOSIT + 1 ether);
    }
}
