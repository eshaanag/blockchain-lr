// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// Import OpenZeppelin contracts (battle-tested, audited code)
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

// import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
// import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title SplitExpense
 * @dev A trustless contract for splitting group expenses and settling payments
 * 
 * How it works:
 * 1. One person pays for a shared expense (e.g., Alice pays $1000 for Airbnb)
 * 2. Creates an expense record with amount and split members
 * 3. Other members pay their share into the contract
 * 4. Contract calculates who's owed what (Alice overpaid, others underpaid)
 * 5. Those who overpaid can withdraw their settlement
 * 
 * Example flow:
 *   Alice: createExpense(1000 ETH, "Airbnb", [alice, bob, carol, dave])
 *   Bob:   payShare(expenseId=0, 250 ETH)  // 1000/4 per person
 *   Carol: payShare(expenseId=0, 250 ETH)
 *   Dave:  payShare(expenseId=0, 250 ETH)
 *   Admin: settleExpense(0)  // Calculate who gets what
 *   Alice: withdraw() → receives 750 ETH (overpayment)
 */
contract SplitExpense is Ownable, ReentrancyGuard {
    
    // ============================================================================
    // DATA STRUCTURES (How we organize information)
    // ============================================================================
    
    /**
     * @dev Expense struct: Represents one shared expense
     * 
     * Think of it like this:
     *   - Alice says: "I paid $1000 for the Airbnb, split among 4 people"
     *   - This struct stores that information
     * 
     * Fields:
     *   - id: Unique identifier (0, 1, 2, ...)
     *   - initiator: Address of who paid (Alice's wallet)
     *   - amount: How much they paid (1000 ETH)
     *   - description: What it was for ("Airbnb", "Food", etc)
     *   - members: Array of addresses in the split (all 4 friends)
     *   - paid: Mapping of who has paid their share (Bob paid 250, Carol paid 0, etc)
     *   - settled: Has this expense been settled? (cannot settle twice)
     */
    struct Expense {
        uint id;
        address initiator;
        uint amount;
        string description;
        address[] members;
        mapping(address => uint) paid;  // How much each person paid toward this expense
        bool settled;
    }
    
    // ============================================================================
    // STATE VARIABLES (The contract's "memory")
    // ============================================================================
    
    /// @dev Maps expense ID to expense data (expenses[0], expenses[1], etc)
    mapping(uint => Expense) public expenses;
    // mapping(uint => Expense) public expenses;
    
    /// @dev Counter for generating unique expense IDs (0, 1, 2, ...)
    uint public expenseCounter;
    
    /// @dev Maps member address to how much they're owed after all settlements
    /// Example: balances[alice] = 750 (Alice is owed 750 ETH)
    /// Example: balances[bob] = 0 (Bob break-even)
    mapping(address => uint) public balances;
    
    /// @dev The group members (hardcoded for this learning version)
    /// In production, this would be dynamic (can add/remove members)
    address[] public members;
    
    /// @dev Mapping to quickly check if someone is a member
    /// Why? Array lookup is O(n), mapping is O(1). Important for gas efficiency.
    mapping(address => bool) public isMember;
    
    // ============================================================================
    // EVENTS (What gets logged on the blockchain)
    // ============================================================================
    
    /// @dev Emitted when an expense is created
    /// Frontends listen to this: "Hey, new expense created!"
    event ExpenseCreated(
        uint indexed expenseId,
        address indexed initiator,
        uint amount,
        string description,
        uint memberCount
    );
    
    /// @dev Emitted when someone pays their share
    event SharePaid(
        uint indexed expenseId,
        address indexed payer,
        uint amount
    );
    
    /// @dev Emitted when an expense is settled
    /// Settlement = contract calculates who owes what
    event ExpenseSettled(
        uint indexed expenseId,
        address[] members
    );
    
    /// @dev Emitted when someone withdraws their settlement
    event Withdrawn(
        address indexed member,
        uint amount
    );
    
    /// @dev Emitted when a member is added
    event MemberAdded(address indexed member);
    
    // ============================================================================
    // MODIFIERS (Access control: who can call what)
    // ============================================================================
    
    /**
     * @dev Only group members can call functions with this modifier
     * 
     * What it does:
     *   1. Checks if msg.sender (caller) is in the members list
     *   2. If not, reverts the entire transaction and returns gas
     *   3. Prevents random people from creating expenses
     * 
     * Why we need it:
     *   - Ethereum is public. Anyone can call any function.
     *   - We don't want Bob from Tokyo creating fake expenses in Alice's group.
     *   - This ensures only authorized members can participate.
     */
    modifier onlyMember() {
        require(isMember[msg.sender], "Only group members can call this");
        _;  // Continue with function execution
    }
    
    /**
     * @dev Prevents reentrancy attacks
     * 
     * What is reentrancy?
     *   A malicious contract could call withdraw() → our contract sends money →
     *   malicious contract calls withdraw() AGAIN before we update balances →
     *   we send money twice!
     * 
     * How nonReentrant works (from OpenZeppelin):
     *   1. Sets a lock: locked = true
     *   2. Runs your function
     *   3. If the function tries to call itself again, the lock prevents it
     *   4. Unlocks: locked = false
     * 
     * This is the pattern: Update state BEFORE external calls (CEI pattern)
     * This modifier is from OpenZeppelin: battle-tested security.
     */
    // Using nonReentrant from OpenZeppelin ReentrancyGuard (inherited)
    
    // ============================================================================
    // CONSTRUCTOR (Runs once when contract is deployed)
    // ============================================================================
    
    /**
     * @dev Initialize the contract with members
     * 
     * In this learning version, we hardcode the 4 members.
     * In production, you'd make this dynamic: owner adds/removes members.
     * 
     * What it does:
     *   1. Calls Ownable constructor (msg.sender becomes the owner)
     *   2. Adds the 4 hardcoded members
     *   3. Marks each member as valid (isMember[address] = true)
     * 
     * Why hardcode?
     *   - Simpler to learn
     *   - Easy to test (we know the addresses)
     *   - In production, replace with addMember() function
     */
    constructor(
        address alice,
        address bob,
        address carol,
        address dave
    ) Ownable(msg.sender) {
        // Add each member to the group
        _addMember(alice);
        _addMember(bob);
        _addMember(carol);
        _addMember(dave);
    }
    
    /**
     * @dev Internal helper to add a member
     * 
     * Why internal?
     *   - Only this contract can call it
     *   - Prevents external code from adding members directly
     * 
     * Why a helper function?
     *   - Avoid code duplication (used in constructor and elsewhere)
     *   - Single source of truth for adding members
     */
    function _addMember(address memberAddress) internal {
        require(memberAddress != address(0), "Cannot add zero address");
        require(!isMember[memberAddress], "Already a member");
        
        members.push(memberAddress);
        isMember[memberAddress] = true;
        
        emit MemberAdded(memberAddress);
    }
    
    // ============================================================================
    // CORE FUNCTIONS (The main logic)
    // ============================================================================
    
    /**
     * @dev Create an expense
     * 
     * Real-world scenario:
     *   Alice paid $1000 for the Airbnb.
     *   She calls this function to register that expense.
     *   The contract stores: "Alice paid 1000 for Airbnb, split among 4 people"
     * 
     * Security checks (Fail Loudly & Early):
     *   1. Only members can create expenses (onlyMember)
     *   2. ETH sent must match the amount (no overpaying by accident)
     *   3. Members array must not be empty
     *   4. All split members must be in the group
     * 
     * How it works (CEI Pattern):
     *   CHECKS: Verify everything is valid (lines below)
     *   EFFECTS: Update contract state (create expense, increment counter)
     *   INTERACTIONS: Send money in? (msg.value already transferred via payable)
     * 
     * @param amount The amount paid (in wei, smallest ETH unit)
     * @param description Description of expense ("Airbnb", "Food", etc)
     * @param splitMembers Array of addresses to split among
     */
    function createExpense(
        uint amount,
        string memory description,
        address[] memory splitMembers
    ) public payable onlyMember {
        
        // CHECKS: Verify all conditions are met
        require(msg.value == amount, "Sent amount must equal specified amount");
        require(amount > 0, "Amount must be greater than 0");
        require(splitMembers.length > 0, "Must have at least 1 member");
        require(splitMembers.length <= members.length, "Cannot split among more people than in group");
        
        // Verify all split members are actually in the group
        // Why? Prevent someone from splitting with unauthorized people
        for (uint i = 0; i < splitMembers.length; i++) {
            require(isMember[splitMembers[i]], "All split members must be in group");
        }
        
        // EFFECTS: Update state (create the expense)
        uint expenseId = expenseCounter;
        
        Expense storage newExpense = expenses[expenseId];
        newExpense.id = expenseId;
        newExpense.initiator = msg.sender;  // Who called this function
        newExpense.amount = amount;
        newExpense.description = description;
        newExpense.members = splitMembers;
        newExpense.settled = false;
        
        // Record that the initiator paid the full amount
        // (They're the one who paid the expense in real life)
        newExpense.paid[msg.sender] = amount;
        
        // Increment counter for next expense
        expenseCounter++;
        
        // INTERACTIONS: Send event (log what happened)
        emit ExpenseCreated(
            expenseId,
            msg.sender,
            amount,
            description,
            splitMembers.length
        );
        
        /**
         * What happens after this function?
         *   - Contract now holds `amount` ETH
         *   - Expense is recorded
         *   - Other members still need to pay their share via payShare()
         * 
         * Gas cost: ~100,000 gas (depends on array size, description length)
         */
    }
    
    /**
     * @dev Pay your share of an expense
     * 
     * Scenario:
     *   Alice paid 1000 ETH for Airbnb (4 people)
     *   Each person owes: 1000 / 4 = 250 ETH
     *   Bob calls this to send his 250 ETH
     * 
     * Why "pull" payment?
     *   - Bob controls when he pays (not forced)
     *   - Contract records he paid (can't deny it)
     *   - Safe if he runs out of money (doesn't block others)
     * 
     * @param expenseId Which expense to pay for
     */
    function payShare(uint expenseId) public payable onlyMember {
        
        // CHECKS: Verify the request is valid
        require(expenseId < expenseCounter, "Expense does not exist");
        
        Expense storage expense = expenses[expenseId];
        
        // Check that this expense hasn't been settled yet
        // Why? After settlement, amounts are finalized. Can't add payments.
        require(!expense.settled, "Expense already settled");
        
        // Calculate: What should this person pay?
        // amount / number of members = per person share
        uint shareAmount = expense.amount / expense.members.length;
        
        // Verify they're paying the correct amount
        require(msg.value == shareAmount, "Payment amount incorrect");
        
        // Verify they're actually supposed to split this expense
        bool isSplittingMember = false;
        for (uint i = 0; i < expense.members.length; i++) {
            if (expense.members[i] == msg.sender) {
                isSplittingMember = true;
                break;
            }
        }
        require(isSplittingMember, "You are not part of this expense split");
        
        // EFFECTS: Record their payment
        expense.paid[msg.sender] += msg.value;
        
        // INTERACTIONS: Emit event
        emit SharePaid(expenseId, msg.sender, msg.value);
        
        /**
         * What happens after?
         *   - Contract balance increases by msg.value
         *   - Their payment is recorded
         *   - When all members have paid, the admin can call settleExpense()
         */
    }
    
    /**
     * @dev Settle an expense (calculate final balances)
     * 
     * After everyone has paid their share, we calculate:
     *   - Who overpaid? (paid more than their share)
     *   - Who underpaid? (paid less than their share)
     *   - Who broke even? (paid exactly their share)
     * 
     * Example:
     *   Expense: 1000 ETH Airbnb, split 4 ways
     *   Share per person: 250 ETH
     *   
     *   Alice paid: 1000 ETH (overpaid by 750)
     *   Bob paid: 250 ETH (break even)
     *   Carol paid: 250 ETH (break even)
     *   Dave paid: 250 ETH (break even)
     *   
     *   After settlement:
     *   balances[alice] += 750  (she's owed money back)
     *   balances[bob] += 0
     *   balances[carol] += 0
     *   balances[dave] += 0
     * 
     * @param expenseId Which expense to settle
     */
    function settleExpense(uint expenseId) public onlyOwner {
        
        // CHECKS
        require(expenseId < expenseCounter, "Expense does not exist");
        
        Expense storage expense = expenses[expenseId];
        
        require(!expense.settled, "Already settled");
        
        // Verify everyone has paid before settling
        // Why? Can't settle if someone owes money yet.
        require(
            allMembersPaid(expenseId),
            "Not all members have paid their share"
        );
        
        // EFFECTS: Calculate and update balances
        uint shareAmount = expense.amount / expense.members.length;
        
        for (uint i = 0; i < expense.members.length; i++) {
            address member = expense.members[i];
            uint amountPaid = expense.paid[member];
            
            // If they paid more than their share, they get money back
            // If they paid less, they're in debt (balances goes negative? No, we handle differently)
            // If they paid exactly, nothing happens
            
            if (amountPaid > shareAmount) {
                // They overpaid, add to what they're owed
                balances[member] += (amountPaid - shareAmount);
            }
            // If they underpaid, they owe money but that's not tracked in balances
            // (We trust the group to handle external settlement)
        }
        
        // Mark as settled (can't settle again)
        expense.settled = true;
        
        // INTERACTIONS
        emit ExpenseSettled(expenseId, expense.members);
    }
    
    /**
     * @dev Withdraw your settlement
     * 
     * After an expense is settled, those who overpaid can claim their money back.
     * 
     * Scenario:
     *   Alice is owed 750 ETH (balances[alice] = 750)
     *   She calls withdraw()
     *   Contract sends 750 ETH to her wallet
     *   Her balance is set to 0
     * 
     * Security pattern (CEI):
     *   CHECKS: Do they have money to withdraw?
     *   EFFECTS: Update their balance to 0 (mark as withdrawn)
     *   INTERACTIONS: Send them the money
     * 
     * Why update balance BEFORE sending?
     *   Reentrancy protection!
     *   If they try to call withdraw() again, their balance is already 0,
     *   so the require() fails. Smart contracts can't re-enter.
     * 
     * Why nonReentrant modifier?
     *   Extra safety. Even if we made a mistake in CEI ordering,
     *   the modifier prevents re-entrance attacks.
     */
    function withdraw() public nonReentrant {
        
        // CHECKS
        uint amount = balances[msg.sender];
        require(amount > 0, "No funds to withdraw");
        
        // EFFECTS: Update balance FIRST (before sending money!)
        // This prevents reentrancy: if they try to re-call withdraw(),
        // their balance is already 0, so it fails.
        balances[msg.sender] = 0;
        
        // INTERACTIONS: Send money (external call, most dangerous part)
        // Why call() instead of transfer()?
        //   - transfer() reverts if recipient is a contract and rejects
        //   - call() is more flexible, but allows reentrancy (so we guard it)
        (bool success, ) = msg.sender.call{value: amount}("");
        
        // Verify the transfer succeeded
        require(success, "Transfer failed");
        
        // Emit event
        emit Withdrawn(msg.sender, amount);
    }
    
    // ============================================================================
    // VIEW FUNCTIONS (Read-only, don't change state, cost no gas)
    // ============================================================================
    
    /**
     * @dev Check if all members have paid their share
     * 
     * Called before settling to ensure everyone has contributed.
     * 
     * @param expenseId Which expense to check
     * @return true if all members have paid, false otherwise
     */
    function allMembersPaid(uint expenseId) public view returns (bool) {
        require(expenseId < expenseCounter, "Expense does not exist");
        
        Expense storage expense = expenses[expenseId];
        uint shareAmount = expense.amount / expense.members.length;
        
        // Check each member
        for (uint i = 0; i < expense.members.length; i++) {
            address member = expense.members[i];
            
            // If anyone hasn't paid their share, return false
            if (expense.paid[member] < shareAmount) {
                return false;
            }
        }
        
        // Everyone paid their share
        return true;
    }
    
    /**
     * @dev Get expense details
     * 
     * Note: Mappings inside structs can't be returned directly,
     * so we return the basic info. Use getPaid() to check who paid what.
     * 
     * @param expenseId Which expense
     * @return id Expense ID
     * @return initiator Address of who paid initially
     * @return amount Total amount in this expense
     * @return description Description of the expense
     * @return memberCount Number of members in this split
     * @return settled Whether this expense has been settled
     */
    function getExpense(uint expenseId) 
        public 
        view 
        returns (uint id, address initiator, uint amount, string memory description, uint memberCount, bool settled) 
    {
        require(expenseId < expenseCounter, "Expense does not exist");
        
        Expense storage expense = expenses[expenseId];
        
        return (
            expense.id,
            expense.initiator,
            expense.amount,
            expense.description,
            expense.members.length,
            expense.settled
        );
    }
    
    /**
     * @dev Get how much a specific person paid toward an expense
     * 
     * @param expenseId Which expense
     * @param member Which person
     * @return Amount they paid
     */
    function getPaid(uint expenseId, address member) 
        public 
        view 
        returns (uint) 
    {
        require(expenseId < expenseCounter, "Expense does not exist");
        return expenses[expenseId].paid[member];
    }
    
    /**
     * @dev Get how much a member is owed (their settlement)
     * 
     * @param member Which member
     * @return Amount owed to them
     */
    function getBalance(address member) public view returns (uint) {
        return balances[member];
    }
    
    /**
     * @dev Get all members
     * 
     * @return Array of member addresses
     */
    function getMembers() public view returns (address[] memory) {
        return members;
    }
    
    /**
     * @dev Get number of members
     * 
     * @return Member count
     */
    function getMemberCount() public view returns (uint) {
        return members.length;
    }
    
    // ============================================================================
    // FALLBACK (What happens if someone sends ETH directly to the contract)
    // ============================================================================
    
    /**
     * @dev Reject direct ETH transfers
     * 
     * Why?
     *   - People must use createExpense() or payShare()
     *   - Direct transfers have no context (which group? which expense?)
     *   - By rejecting, we force proper function calls
     */
    receive() external payable {
        revert("Send ETH via createExpense() or payShare()");
    }
}
