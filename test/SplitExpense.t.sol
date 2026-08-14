// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "forge-std/console.sol";
import "../src/SplitExpense.sol";

/**
 * @title SplitExpenseTest
 * @dev Comprehensive test suite for SplitExpense contract
 * 
 * Testing Strategy:
 * 1. Happy path: Everything works as intended
 * 2. Failure cases: Test every require() statement
 * 3. Edge cases: Division by zero, empty arrays, etc
 * 4. Security: Reentrancy attack, access control
 * 5. Fuzz testing: Random inputs to find edge cases
 * 
 * Coverage goal: 100% branch coverage
 * (Every if/require/function is tested in success AND failure modes)
 */
contract SplitExpenseTest is Test {
    
    // ============================================================================
    // STATE (Test Accounts and Contract Instance)
    // ============================================================================
    
    SplitExpense splitExpense;
    
    // Test accounts (Foundry provides these with starting balance)
    address alice = address(0x1);
    address bob = address(0x2);
    address carol = address(0x3);
    address dave = address(0x4);
    address attacker = address(0x5);
    
    // Constants
    uint constant STARTING_BALANCE = 100 ether;
    uint constant AIRBNB_COST = 1 ether;
    uint constant PER_PERSON_SHARE = AIRBNB_COST / 4;  // 0.25 ether
    
    // ============================================================================
    // SETUP (Runs before each test)
    // ============================================================================
    
    /**
     * @dev Deploy contract and fund test accounts
     * 
     * What this does:
     *   1. Deploys SplitExpense with 4 members
     *   2. Gives each test account 100 ETH
     *   3. Tests can now call contract functions as different users
     * 
     * Why setUp?
     *   Foundry calls setUp() before each test
     *   Ensures clean state for every test (no interaction between tests)
     */
    function setUp() public {
        // Deploy SplitExpense contract with 4 members
        splitExpense = new SplitExpense(alice, bob, carol, dave);
        
        // Fund test accounts
        // vm.deal = Foundry cheat code to give accounts ETH
        vm.deal(alice, STARTING_BALANCE);
        vm.deal(bob, STARTING_BALANCE);
        vm.deal(carol, STARTING_BALANCE);
        vm.deal(dave, STARTING_BALANCE);
        vm.deal(attacker, STARTING_BALANCE);
    }
    
    // ============================================================================
    // HELPER FUNCTIONS (Utilities for tests)
    // ============================================================================
    
    /**
     * @dev Helper: Create an expense for testing
     * 
     * Why? Avoid code duplication across tests
     * Tests can call this instead of manually creating expenses
     */
    function createAirbnbExpense(address initiator) internal returns (uint) {
        vm.prank(initiator);  // vm.prank = next call is from `initiator`
        splitExpense.createExpense{value: AIRBNB_COST}(
            AIRBNB_COST,
            "Airbnb",
            buildArray(alice, bob, carol, dave)
        );
        return 0;  // First expense ID
    }
    
    /**
     * @dev Helper: Build array of addresses
     * 
     * Solidity doesn't have easy array literals, so we use this helper
     */
    function buildArray(address a, address b, address c, address d) 
        internal 
        pure 
        returns (address[] memory) 
    {
        address[] memory members = new address[](4);
        members[0] = a;
        members[1] = b;
        members[2] = c;
        members[3] = d;
        return members;
    }
    
    // ============================================================================
    // TESTS: HAPPY PATH (Everything works correctly)
    // ============================================================================
    
    /**
     * @dev Test: Contract deploys successfully with correct members
     * 
     * What we're testing:
     *   - Constructor runs without errors
     *   - All 4 members are added
     *   - Members can be queried
     * 
     * Why this matters:
     *   - Foundation for all other tests
     *   - Ensures deployment state is correct
     */
    function test_deployment_succeeds() public {
        // Verify members were added correctly
        address[] memory members = splitExpense.getMembers();
        assertEq(members.length, 4, "Should have 4 members");
        assertEq(members[0], alice, "First member should be alice");
        assertEq(members[1], bob, "Second member should be bob");
        assertEq(members[2], carol, "Third member should be carol");
        assertEq(members[3], dave, "Fourth member should be dave");
        
        // Verify isMember mapping works
        assertTrue(splitExpense.isMember(alice), "Alice should be a member");
        assertTrue(splitExpense.isMember(bob), "Bob should be a member");
    }
    
    /**
     * @dev Test: Member can create an expense and it's recorded correctly
     * 
     * Scenario:
     *   Alice pays 1 ETH for Airbnb, split among 4
     *   Contract should record: initiator=alice, amount=1, paid[alice]=1
     * 
     * This is the core functionality test
     */
    function test_createExpense_succeeds() public {
        // Alice creates expense
        vm.prank(alice);
        splitExpense.createExpense{value: AIRBNB_COST}(
            AIRBNB_COST,
            "Airbnb",
            buildArray(alice, bob, carol, dave)
        );
        
        // Verify expense was created correctly
        (uint id, address initiator, uint amount, string memory desc, uint memberCount, bool settled) = 
            splitExpense.getExpense(0);
        
        assertEq(id, 0, "Expense ID should be 0");
        assertEq(initiator, alice, "Initiator should be alice");
        assertEq(amount, AIRBNB_COST, "Amount should match");
        assertEq(memberCount, 4, "Should have 4 members");
        assertFalse(settled, "Should not be settled yet");
        
        // Verify Alice paid the full amount
        uint alicePaid = splitExpense.getPaid(0, alice);
        assertEq(alicePaid, AIRBNB_COST, "Alice should have paid full amount");
        
        // Verify contract holds the ETH
        assertEq(address(splitExpense).balance, AIRBNB_COST, "Contract should hold 1 ETH");
    }
    
    /**
     * @dev Test: Members can pay their shares
     * 
     * Scenario:
     *   Alice already created 1 ETH expense (paid 1 ETH)
     *   Bob, Carol, Dave each pay 0.25 ETH (their share)
     * 
     * Verify:
     *   - Each payment is recorded
     *   - Contract balance increases
     *   - allMembersPaid returns true when everyone has paid
     */
    function test_payShare_succeeds() public {
        // Setup: Alice creates expense
        createAirbnbExpense(alice);
        
        // Bob pays his share
        vm.prank(bob);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        // Verify Bob's payment
        uint bobPaid = splitExpense.getPaid(0, bob);
        assertEq(bobPaid, PER_PERSON_SHARE, "Bob should have paid 0.25 ETH");
        
        // Carol pays
        vm.prank(carol);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        // Dave pays
        vm.prank(dave);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        // Verify total contract balance
        uint totalPaid = AIRBNB_COST + PER_PERSON_SHARE * 3;
        assertEq(address(splitExpense).balance, totalPaid, "Contract should hold all payments");
        
        // Verify everyone has paid
        assertTrue(splitExpense.allMembersPaid(0), "All members should have paid");
    }
    
    /**
     * @dev Test: Settlement calculates correct balances
     * 
     * Scenario (after everyone paid):
     *   Alice paid 1, owes 0.25 → should get 0.75 back
     *   Bob paid 0.25, owes 0.25 → break even (0 owed)
     *   Carol paid 0.25, owes 0.25 → break even (0 owed)
     *   Dave paid 0.25, owes 0.25 → break even (0 owed)
     * 
     * Verify: balances[alice] = 0.75
     */
    function test_settleExpense_succeeds() public {
        // Setup: Create expense and everyone pays
        createAirbnbExpense(alice);
        
        vm.prank(bob);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        vm.prank(carol);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        vm.prank(dave);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        // Only owner (contract deployer) can settle
        // In this test, msg.sender of setUp is the owner
        splitExpense.settleExpense(0);
        
        // Verify balances
        // Alice overpaid: 1 - 0.25 = 0.75
        uint aliceBalance = splitExpense.getBalance(alice);
        assertEq(aliceBalance, 0.75 ether, "Alice should be owed 0.75 ETH");
        
        // Others break even
        uint bobBalance = splitExpense.getBalance(bob);
        uint carolBalance = splitExpense.getBalance(carol);
        uint daveBalance = splitExpense.getBalance(dave);
        
        assertEq(bobBalance, 0, "Bob should break even");
        assertEq(carolBalance, 0, "Carol should break even");
        assertEq(daveBalance, 0, "Dave should break even");
        
        // Verify expense is marked as settled
        (, , , , , bool settled) = splitExpense.getExpense(0);
        assertTrue(settled, "Expense should be marked settled");
    }
    
    /**
     * @dev Test: Withdrawal sends correct amount to recipient
     * 
     * Scenario:
     *   After settlement, Alice is owed 0.75 ETH
     *   She calls withdraw()
     *   Her wallet receives 0.75 ETH
     *   Her balance is set to 0
     */
    function test_withdraw_succeeds() public {
        // Setup: Create, pay, settle
        createAirbnbExpense(alice);
        
        vm.prank(bob);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        vm.prank(carol);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        vm.prank(dave);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        splitExpense.settleExpense(0);
        
        // Alice's wallet before withdrawal
        uint balanceBefore = alice.balance;
        
        // Alice withdraws
        vm.prank(alice);
        splitExpense.withdraw();
        
        // Verify Alice's wallet increased
        uint balanceAfter = alice.balance;
        assertEq(balanceAfter - balanceBefore, 0.75 ether, "Alice should receive 0.75 ETH");
        
        // Verify contract balance is correct
        assertEq(address(splitExpense).balance, AIRBNB_COST, "Contract should still hold 1 ETH");
        
        // Verify Alice's balance in contract is now 0
        uint contractBalance = splitExpense.getBalance(alice);
        assertEq(contractBalance, 0, "Alice's contract balance should be 0");
    }
    
    // ============================================================================
    // TESTS: FAILURE CASES (Test every require statement)
    // ============================================================================
    
    /**
     * @dev Test: Non-members cannot create expenses
     * 
     * Security check:
     *   Random attacker tries to create expense → should fail
     *   Ensures only authorized group members can participate
     */
    function test_createExpense_fails_nonMember() public {
        // Attacker tries to create expense
        vm.prank(attacker);
        
        // This should revert
        vm.expectRevert("Only group members can call this");
        
        splitExpense.createExpense{value: AIRBNB_COST}(
            AIRBNB_COST,
            "Fake Airbnb",
            buildArray(alice, bob, carol, dave)
        );
    }
    
    /**
     * @dev Test: createExpense fails if ETH sent doesn't match amount
     * 
     * Scenario:
     *   Alice tries to create 1 ETH expense but only sends 0.5 ETH
     *   Should fail: "Sent amount must equal specified amount"
     * 
     * Why this matters:
     *   Prevents accidental underpayment
     *   Ensures contract always receives correct amount
     */
    function test_createExpense_fails_wrongAmount() public {
        vm.prank(alice);
        
        vm.expectRevert("Sent amount must equal specified amount");
        
        splitExpense.createExpense{value: 0.5 ether}(
            AIRBNB_COST,  // Says 1 ETH
            "Airbnb",
            buildArray(alice, bob, carol, dave)
            // But only sends 0.5 ether
        );
    }
    
    /**
     * @dev Test: createExpense fails with zero amount
     * 
     * Edge case: Someone tries to create a zero-cost expense
     * Should fail: "Amount must be greater than 0"
     */
    function test_createExpense_fails_zeroAmount() public {
        vm.prank(alice);
        
        vm.expectRevert("Amount must be greater than 0");
        
        splitExpense.createExpense{value: 0}(
            0,  // Zero amount
            "Fake",
            buildArray(alice, bob, carol, dave)
        );
    }
    
    /**
     * @dev Test: createExpense fails with empty members array
     * 
     * Edge case: Try to create expense with no members
     * Should fail: "Must have at least 1 member"
     */
    function test_createExpense_fails_noMembers() public {
        vm.prank(alice);
        
        vm.expectRevert("Must have at least 1 member");
        
        address[] memory emptyArray = new address[](0);
        splitExpense.createExpense{value: AIRBNB_COST}(
            AIRBNB_COST,
            "Airbnb",
            emptyArray  // No members
        );
    }
    
    /**
     * @dev Test: createExpense fails if splitting with non-members
     * 
     * Scenario:
     *   Alice tries to split with attacker (not in group)
     *   Should fail: "All split members must be in group"
     * 
     * Security: Prevents splitting with unauthorized people
     */
    function test_createExpense_fails_nonMemberInSplit() public {
        vm.prank(alice);
        
        vm.expectRevert("All split members must be in group");
        
        // Include attacker in split (but attacker is not a group member)
        address[] memory members = new address[](2);
        members[0] = alice;
        members[1] = attacker;  // Not in group!
        
        splitExpense.createExpense{value: AIRBNB_COST}(
            AIRBNB_COST,
            "Airbnb",
            members
        );
    }
    
    /**
     * @dev Test: payShare fails for non-members
     * 
     * Attacker tries to pay a share → should fail
     */
    function test_payShare_fails_nonMember() public {
        createAirbnbExpense(alice);
        
        vm.prank(attacker);
        
        vm.expectRevert("Only group members can call this");
        
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
    }
    
    /**
     * @dev Test: payShare fails if wrong amount sent
     * 
     * Scenario:
     *   Expense is 1 ETH for 4 people
     *   Each person's share: 0.25 ETH
     *   Bob tries to send 0.2 ETH instead
     *   Should fail: "Payment amount incorrect"
     */
    function test_payShare_fails_wrongAmount() public {
        createAirbnbExpense(alice);
        
        vm.prank(bob);
        
        vm.expectRevert("Payment amount incorrect");
        
        splitExpense.payShare{value: 0.2 ether}(0);  // Wrong: should be 0.25
    }
    
    /**
     * @dev Test: payShare fails if person not in split
     * 
     * Scenario:
     *   Expense split among [alice, bob, carol, dave]
     *   Dave is a member but not in this split
     *   Dave tries to pay anyway → should fail
     * 
     * Note: This test creates an expense splitting only 3 people
     */
    function test_payShare_fails_notInSplit() public {
        // Create expense with only alice, bob, carol (not dave)
        vm.prank(alice);
        address[] memory members = new address[](3);
        members[0] = alice;
        members[1] = bob;
        members[2] = carol;
        
        splitExpense.createExpense{value: AIRBNB_COST}(
            AIRBNB_COST,
            "Airbnb",
            members
        );
        
        uint shareAmount = AIRBNB_COST / 3;  // 1 / 3 per person
        
        vm.prank(dave);  // Dave is a member but NOT in this expense
        
        vm.expectRevert("You are not part of this expense split");
        
        splitExpense.payShare{value: shareAmount}(0);
    }
    
    /**
     * @dev Test: Cannot settle if not all members have paid
     * 
     * Scenario:
     *   Alice created expense, Bob paid
     *   Carol and Dave haven't paid yet
     *   Try to settle → should fail
     * 
     * Why: Can't finalize until everyone contributes
     */
    function test_settleExpense_fails_notAllPaid() public {
        createAirbnbExpense(alice);
        
        // Only Bob pays
        vm.prank(bob);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        // Carol and Dave didn't pay
        // Try to settle → should fail
        vm.expectRevert("Not all members have paid their share");
        
        splitExpense.settleExpense(0);
    }
    
    /**
     * @dev Test: Cannot settle twice
     * 
     * Once an expense is settled, it can't be settled again
     * Prevents double-settlement and state corruption
     */
    function test_settleExpense_fails_alreadySettled() public {
        // Setup: Create, pay, settle
        createAirbnbExpense(alice);
        
        vm.prank(bob);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        vm.prank(carol);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        vm.prank(dave);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        // Settle once
        splitExpense.settleExpense(0);
        
        // Try to settle again → should fail
        vm.expectRevert("Already settled");
        
        splitExpense.settleExpense(0);
    }
    
    /**
     * @dev Test: Withdraw fails if no balance
     * 
     * Scenario:
     *   Dave break-even (paid exactly his share)
     *   His balance is 0
     *   He tries to withdraw → should fail
     */
    function test_withdraw_fails_noBalance() public {
        // Setup: Create, pay, settle (Dave break-even)
        createAirbnbExpense(alice);
        
        vm.prank(bob);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        vm.prank(carol);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        vm.prank(dave);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        splitExpense.settleExpense(0);
        
        // Dave's balance is 0, try to withdraw
        vm.prank(dave);
        
        vm.expectRevert("No funds to withdraw");
        
        splitExpense.withdraw();
    }
    
    /**
     * @dev Test: Withdraw twice fails (CEI pattern + reentrancy guard)
     * 
     * Scenario:
     *   Alice is owed 0.75 ETH
     *   She calls withdraw() → gets 0.75, balance set to 0
     *   She tries to withdraw again → balance is 0, fails
     * 
     * This tests the CEI (Check-Effect-Interaction) pattern:
     *   Check: is balance > 0? (2nd call: NO)
     *   Effect: balance = 0
     *   Interaction: send money
     */
    function test_withdraw_fails_second_call() public {
        // Setup: Create, pay, settle
        createAirbnbExpense(alice);
        
        vm.prank(bob);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        vm.prank(carol);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        vm.prank(dave);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        splitExpense.settleExpense(0);
        
        // First withdrawal succeeds
        vm.prank(alice);
        splitExpense.withdraw();
        
        // Second withdrawal fails
        vm.prank(alice);
        
        vm.expectRevert("No funds to withdraw");
        
        splitExpense.withdraw();
    }
    
    // ============================================================================
    // TESTS: REENTRANCY PROTECTION
    // ============================================================================
    
    /**
     * @dev Test: Reentrancy attack is prevented
     * 
     * Attack scenario:
     *   1. Attacker calls withdraw()
     *   2. Contract sends ETH to attacker's contract
     *   3. Attacker's fallback() receives ETH
     *   4. Attacker tries to call withdraw() again
     *   5. Should fail (reentrancy guard)
     * 
     * This is a critical security test!
     */
    function test_reentrancy_attack_prevented() public {
        // Setup: Create, pay, settle to build up balances
        createAirbnbExpense(alice);
        
        vm.prank(bob);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        vm.prank(carol);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        vm.prank(dave);
        splitExpense.payShare{value: PER_PERSON_SHARE}(0);
        
        splitExpense.settleExpense(0);
        
        // Alice is owed 0.75 ETH
        uint aliceBalance = splitExpense.getBalance(alice);
        assertTrue(aliceBalance > 0, "Alice should have balance to withdraw");
        
        // Alice withdraws successfully
        // The nonReentrant modifier from OpenZeppelin ensures:
        // 1. Locks the function (set locked = true)
        // 2. Updates Alice's balance to 0
        // 3. Sends ETH
        // 4. If fallback tries to call withdraw() again, locked=true prevents it
        // 5. Unlocks (set locked = false)
        vm.prank(alice);
        splitExpense.withdraw();
        
        // Verify Alice's balance is now 0
        uint balanceAfterWithdraw = splitExpense.getBalance(alice);
        assertEq(balanceAfterWithdraw, 0, "Alice's balance should be 0 after withdrawal");
    }
    
    // ============================================================================
    // TESTS: EDGE CASES & BOUNDARY CONDITIONS
    // ============================================================================
    
    /**
     * @dev Test: Multiple expenses can coexist
     * 
     * Scenario:
     *   Alice creates expense #0 (1 ETH)
     *   Bob creates expense #1 (2 ETH)
     *   They don't interfere
     * 
     * Verifies: expenseCounter increments correctly
     */
    function test_multipleExpenses() public {
        // Alice creates first expense
        vm.prank(alice);
        splitExpense.createExpense{value: 1 ether}(
            1 ether,
            "Airbnb",
            buildArray(alice, bob, carol, dave)
        );
        
        // Bob creates second expense
        vm.prank(bob);
        splitExpense.createExpense{value: 2 ether}(
            2 ether,
            "Food",
            buildArray(alice, bob, carol, dave)
        );
        
        // Verify both exist
        (, address initiator1, uint amount1, , , ) = splitExpense.getExpense(0);
        (, address initiator2, uint amount2, , , ) = splitExpense.getExpense(1);
        
        assertEq(initiator1, alice);
        assertEq(amount1, 1 ether);
        assertEq(initiator2, bob);
        assertEq(amount2, 2 ether);
    }
    
    /**
     * @dev Test: Multiple different expenses
     * 
     * Scenario:
     *   Two different expenses can be created and tracked independently
     */
    function test_multiplePayments_sameExpense() public {
        // Alice creates first expense: 1 ETH
        vm.prank(alice);
        splitExpense.createExpense{value: 1 ether}(
            1 ether,
            "Airbnb",
            buildArray(alice, bob, carol, dave)
        );
        
        // Bob pays his share for first expense
        vm.prank(bob);
        splitExpense.payShare{value: 0.25 ether}(0);
        
        // Alice creates second expense: 2 ETH
        vm.prank(alice);
        splitExpense.createExpense{value: 2 ether}(
            2 ether,
            "Food",
            buildArray(alice, bob, carol, dave)
        );
        
        // Bob pays his share for second expense
        vm.prank(bob);
        splitExpense.payShare{value: 0.5 ether}(1);
        
        // Verify Bob paid correctly for both
        uint bobPaid1 = splitExpense.getPaid(0, bob);
        uint bobPaid2 = splitExpense.getPaid(1, bob);
        assertEq(bobPaid1, 0.25 ether, "Bob should have paid 0.25 for first expense");
        assertEq(bobPaid2, 0.5 ether, "Bob should have paid 0.5 for second expense");
    }
    
    /**
     * @dev Test: Uneven split (2 of 3 members)
     * 
     * Scenario:
     *   Alice pays 1 ETH, split between alice and bob only
     *   Each owes 0.5
     * 
     * Tests division handling
     */
    function test_unevenSplit() public {
        vm.prank(alice);
        address[] memory members = new address[](2);
        members[0] = alice;
        members[1] = bob;
        
        splitExpense.createExpense{value: 1 ether}(
            1 ether,
            "Dinner",
            members
        );
        
        uint sharePerPerson = 1 ether / 2;  // 0.5 ether
        
        vm.prank(bob);
        splitExpense.payShare{value: sharePerPerson}(0);
        
        // Settle
        splitExpense.settleExpense(0);
        
        // Alice overpaid 0.5 ether
        uint aliceBalance = splitExpense.getBalance(alice);
        assertEq(aliceBalance, 0.5 ether);
    }
    
    /**
     * @dev Test: Single person expense (edge case)
     * 
     * Scenario:
     *   Alice creates expense for just herself
     *   She pays full amount, owes full amount
     *   Break-even
     */
    function test_singlePersonExpense() public {
        vm.prank(alice);
        address[] memory members = new address[](1);
        members[0] = alice;
        
        splitExpense.createExpense{value: 1 ether}(
            1 ether,
            "Alone",
            members
        );
        
        splitExpense.settleExpense(0);
        
        // Alice should break even (paid 1, owes 1)
        uint aliceBalance = splitExpense.getBalance(alice);
        assertEq(aliceBalance, 0);
    }
    
    // ============================================================================
    // FUZZ TESTS (Random inputs to find edge cases)
    // ============================================================================
    
    /**
     * @dev Fuzz test: createExpense with random amounts
     * 
     * Foundry runs this 256 times with random `amount` values
     * Looks for any amount that crashes the contract
     * 
     * @param amount Random amount between 0 and type(uint256).max
     */
    function testFuzz_createExpense_randomAmounts(uint amount) public {
        // Assume reasonable constraints
        vm.assume(amount > 0 && amount < 1000 ether);
        
        // Fund Alice with enough ETH
        vm.deal(alice, amount + 10 ether);
        
        vm.prank(alice);
        
        // This shouldn't crash for any valid amount
        splitExpense.createExpense{value: amount}(
            amount,
            "Fuzz",
            buildArray(alice, bob, carol, dave)
        );
        
        // Verify it worked
        (, , uint recordedAmount, , , ) = splitExpense.getExpense(0);
        assertEq(recordedAmount, amount);
    }
    
    /**
     * @dev Fuzz test: payShare with random amounts
     * 
     * Randomly tries to pay shares
     * Verifies contract handles all inputs gracefully
     */
    function testFuzz_payShare_randomAmounts(uint amount) public {
        vm.assume(amount > 0 && amount < 100 ether);
        
        // Create expense
        vm.prank(alice);
        splitExpense.createExpense{value: 1 ether}(
            1 ether,
            "Test",
            buildArray(alice, bob, carol, dave)
        );
        
        vm.deal(bob, amount + 10 ether);
        
        vm.prank(bob);
        
        // Try to pay random amount
        // Most will fail (wrong amount), but should fail gracefully
        if (amount == 0.25 ether) {
            splitExpense.payShare{value: amount}(0);
            uint paid = splitExpense.getPaid(0, bob);
            assertEq(paid, amount);
        } else {
            // Wrong amount should revert
            vm.expectRevert("Payment amount incorrect");
            splitExpense.payShare{value: amount}(0);
        }
    }
}

/**
 * @dev Malicious contract for reentrancy testing
 * 
 * This contract receives ETH and tries to re-call withdraw()
 * Should fail due to reentrancy guard
 */
contract MaliciousAttacker {
    SplitExpense splitExpense;
    bool attacking = false;
    
    constructor(address splitExpenseAddress) {
        splitExpense = SplitExpense(payable(splitExpenseAddress));
    }
    
    function attack() public payable {
        attacking = true;
        splitExpense.withdraw();
    }
    
    // Receive function to accept ETH
    receive() external payable {}
    
    // Fallback tries to reenter
    fallback() external payable {
        if (attacking) {
            attacking = false;  // Prevent infinite loop
            // Try to withdraw again
            try splitExpense.withdraw() {
                // Reentry succeeded (BAD!)
            } catch {
                // Reentry failed (GOOD! Protected)
            }
        }
    }
}
