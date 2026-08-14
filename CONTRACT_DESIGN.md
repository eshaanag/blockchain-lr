# SplitExpense Contract: Architecture Design

You've got Foundry + anvil running. Before we write code, let's design the contract on paper.

---

## The Problem We're Solving

Real-world scenario:
- 4 friends go on a trip
- One person pays $1000 for the Airbnb
- Another pays $400 for food
- Now: "Who owes who? Let's settle after the trip."
- Often: People forget, disputes arise, money gets chased.

**Smart contract solution:**
- Hold funds in escrow (contract owns the money)
- Record what each person owes
- Only release funds when conditions are met (e.g., everyone has paid their share)
- Transparent, auditable, no trust needed

---

## Contract Responsibilities (What It Does)

The contract needs to:

1. **Hold funds** (ETH) from group members
2. **Track expenses** (who paid how much, for what)
3. **Calculate splits** (who owes who, how much)
4. **Let members pay their share** (contribute to the pool)
5. **Release funds** when all members have settled
6. **Let members withdraw** their settlement (pull payment pattern)

---

## Data Structures (State = Memory)

Think of these as your contract's "database":

### Expense (one-time event)
```solidity
struct Expense {
    uint id;                           // Unique ID
    address initiator;                 // Who paid originally
    uint amount;                       // How much they paid
    string description;                // "Airbnb", "Food", etc.
    address[] members;                 // Who should split this?
    mapping(address => uint) paid;     // Who has paid their share
    bool settled;                      // Has this been settled?
}
```

**Example:**
```
Expense #1:
  initiator: Alice (paid the full amount)
  amount: $1000 (Airbnb)
  members: [Alice, Bob, Carol, Dave]
  paid: {Alice: $1000, Bob: $0, Carol: $0, Dave: $0}  ← Start here
  settled: false
```

### Split Calculation
When Alice creates an expense for $1000 with 4 members:
- Each person's share: $1000 / 4 = $250
- Alice already paid $1000, so she's owed $750 ($1000 - $250)
- Bob, Carol, Dave each owe $250

### Contract State Variables
```solidity
mapping(uint => Expense) public expenses;           // Store all expenses
mapping(address => uint) public balances;           // How much each person is owed (after all splits)
uint public expenseCounter;                         // To generate unique IDs
address[] public members;                           // Group members
uint public requiredMembers;                        // How many people in the group
bool public locked;                                 // Reentrancy guard
```

---

## Function Flow (The "Happy Path")

Let's trace what happens:

### Step 1: Create Expense
```solidity
function createExpense(
    uint amount,
    string memory description,
    address[] memory splitMembers
) public payable {
    // Require: msg.sender sends the actual ETH
    require(msg.value == amount, "Send the exact amount");
    
    // Create an expense record
    expenses[expenseCounter] = Expense({
        id: expenseCounter,
        initiator: msg.sender,
        amount: amount,
        description: description,
        members: splitMembers,
        settled: false
    });
    
    expenseCounter++;
    emit ExpenseCreated(msg.sender, amount, description);
}
```

**Real example:**
```
Alice calls: createExpense(1000 ETH, "Airbnb", [Alice, Bob, Carol, Dave])
           and sends 1000 ETH

Result:
- Contract now holds 1000 ETH
- Expense #1 is created
- Alice is the initiator
```

### Step 2: Members Pay Their Share
```solidity
function payShare(uint expenseId) public payable {
    Expense storage expense = expenses[expenseId];
    
    // Calculate: amount / number of members
    uint shareAmount = expense.amount / expense.members.length;
    
    require(msg.value == shareAmount, "Pay exact share");
    require(!expense.settled, "Already settled");
    
    // Record that this person paid
    expense.paid[msg.sender] += msg.value;
    
    emit SharePaid(msg.sender, expenseId, msg.value);
}
```

**Real example (after Alice creates):**
```
Bob calls:   payShare(1) and sends 250 ETH
Carol calls: payShare(1) and sends 250 ETH
Dave calls:  payShare(1) and sends 250 ETH

Now contract holds: 1000 (original) + 250 + 250 + 250 = 1750 ETH

expense.paid:
  Alice: 1000 (she paid originally)
  Bob: 250
  Carol: 250
  Dave: 250
  Total: 1750 ✓
```

### Step 3: Settle the Expense
```solidity
function settleExpense(uint expenseId) public {
    Expense storage expense = expenses[expenseId];
    
    // Verify all members have paid their share
    require(allMembersPaid(expenseId), "Not everyone has paid");
    require(!expense.settled, "Already settled");
    
    // Calculate net balance for each person
    // Alice paid 1000, owes 250 → owed 750
    // Bob paid 250, owes 250 → owed 0
    // Carol paid 250, owes 250 → owed 0
    // Dave paid 250, owes 250 → owed 0
    
    uint shareAmount = expense.amount / expense.members.length;
    
    for (uint i = 0; i < expense.members.length; i++) {
        address member = expense.members[i];
        uint paid = expense.paid[member];
        uint owed = shareAmount;  // Everyone owes the same share
        
        if (paid > owed) {
            balances[member] += (paid - owed);  // They're owed money
        } else if (paid < owed) {
            balances[member] -= (owed - paid);  // They owe money
        }
        // else: break even
    }
    
    expense.settled = true;
    emit ExpenseSettled(expenseId);
}
```

**Real example:**
```
After everyone pays, call: settleExpense(1)

Calculations:
  Alice: paid 1000, owed 250 → balance += 750
  Bob:   paid 250,  owed 250 → balance += 0
  Carol: paid 250,  owed 250 → balance += 0
  Dave:  paid 250,  owed 250 → balance += 0

balances = {Alice: +750, Bob: 0, Carol: 0, Dave: 0}

Meaning: Contract owes Alice 750 ETH (she overpaid)
```

### Step 4: Withdraw Settlement (Pull Pattern)
```solidity
function withdraw() public nonReentrant {
    uint amount = balances[msg.sender];
    require(amount > 0, "Nothing to withdraw");
    
    balances[msg.sender] = 0;  // Clear first (CEI pattern)
    
    (bool success, ) = msg.sender.call{value: amount}("");
    require(success, "Transfer failed");
    
    emit Withdrawn(msg.sender, amount);
}
```

**Real example:**
```
Alice calls: withdraw()

Contract does:
  1. Check: balances[Alice] = 750 ✓
  2. Set: balances[Alice] = 0
  3. Send: 750 ETH to Alice
  4. Alice's wallet now has +750 ETH
```

---

## Why This Architecture? (Key Decisions)

### Why Escrow?
- ❌ Without: Alice pays, then begs Bob for $250. Maybe Bob forgets, maybe they argue.
- ✅ With: Alice pays the contract, Bob pays the contract, contract settles automatically. No trust needed.

### Why Pull Pattern (Withdraw)?
- ❌ Push: Contract tries to send money to all 4 people. If Bob's wallet rejects it, everyone else gets stuck.
- ✅ Pull: Contract records how much each person is owed. They withdraw when ready. One person's issue doesn't block others.

### Why Settle Explicitly?
- ❌ Auto: Settle immediately after last payment. Problem: you can't add expenses retroactively.
- ✅ Explicit: Group settles when they decide. Lets you add more expenses before settling.

### Why Events?
- Frontends listen to events: "Hey, I got 750 ETH to withdraw!"
- Indexers (Etherscan) record all events
- Auditors can replay the history

---

## Security Considerations (Built Into Design)

### 1. Reentrancy Guard
```solidity
mapping(bool) private locked;

modifier nonReentrant() {
    require(!locked, "No reentrancy");
    locked = true;
    _;
    locked = false;
}
```

**Why:** Malicious contract could call `withdraw()` twice in one transaction. This prevents it.

### 2. Checks-Effects-Interactions (CEI)
```solidity
function withdraw() public nonReentrant {
    uint amount = balances[msg.sender];  // CHECKS
    require(amount > 0, "...");
    
    balances[msg.sender] = 0;            // EFFECTS (update state)
    
    (bool success, ) = msg.sender.call{value: amount}("");  // INTERACTIONS
    require(success, "...");
}
```

**Why:** Always update your state *before* external calls. If they re-enter, your state is already safe.

### 3. Fail Loudly (Require at Top)
```solidity
function payShare(uint expenseId) public payable {
    Expense storage expense = expenses[expenseId];
    
    require(msg.value == shareAmount, "Wrong amount");   // ← Fail first
    require(!expense.settled, "Already settled");
    
    // ... rest of logic
}
```

**Why:** If you fail deep in a function, you've already done gas-expensive operations for nothing.

### 4. No Overflow/Underflow
Solidity 0.8+ checks this automatically.
```solidity
balances[member] += amount;  // Can't overflow
balances[member] -= amount;  // Can't underflow (would revert)
```

---

## Data Flow Diagram (Visual)

```
┌─────────────────────────────────────────────────────────┐
│                   SplitExpense Contract                  │
│                     (Holds ETH)                          │
└─────────────────────────────────────────────────────────┘
                           ↑
                           │
        ┌──────────────────┼──────────────────┐
        │                  │                  │
    Alice           Bob, Carol, Dave         Alice
    sends 1000      each send 250           withdraws 750
       ETH              ETH                     ETH
        │                  │                  │
        ↓                  ↓                  ↓
   createExpense()   payShare()          withdraw()
        │                  │                  │
        └──────────────────┼──────────────────┘
                           │
                    settleExpense()
                   (calculates who's owed)
```

---

## Function List (What We'll Write)

```solidity
// Admin
function addMember(address newMember) public onlyOwner
  → Add someone to the group

function removeMember(address member) public onlyOwner
  → Remove someone (careful: what about ongoing expenses?)

// Expenses
function createExpense(uint amount, string memory description, address[] memory splitMembers) public payable
  → Someone pays, creates an expense record

function payShare(uint expenseId) public payable
  → Other group members pay their share

function settleExpense(uint expenseId) public
  → Calculate who's owed what

// Withdrawal
function withdraw() public nonReentrant
  → Claim your settlement

// Queries
function getExpense(uint expenseId) public view returns (Expense memory)
  → Check an expense

function getBalance(address member) public view returns (uint)
  → Check how much someone is owed

function hasAllPaid(uint expenseId) public view returns (bool)
  → Check if everyone has paid their share
```

---

## Events (What Gets Logged)

```solidity
event ExpenseCreated(address indexed initiator, uint amount, string description);
event SharePaid(address indexed payer, uint indexed expenseId, uint amount);
event ExpenseSettled(uint indexed expenseId);
event Withdrawn(address indexed member, uint amount);
event MemberAdded(address indexed newMember);
event MemberRemoved(address indexed member);
```

---

## Contract Skeleton (What We'll Build)

```solidity
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

contract SplitExpense is Ownable, ReentrancyGuard {
    struct Expense {
        uint id;
        address initiator;
        uint amount;
        string description;
        address[] members;
        mapping(address => uint) paid;
        bool settled;
    }
    
    mapping(uint => Expense) public expenses;
    mapping(address => uint) public balances;
    uint public expenseCounter;
    address[] public members;
    
    event ExpenseCreated(address indexed initiator, uint amount, string description);
    event SharePaid(address indexed payer, uint indexed expenseId, uint amount);
    event ExpenseSettled(uint indexed expenseId);
    event Withdrawn(address indexed member, uint amount);
    
    // Functions we'll implement:
    // - createExpense()
    // - payShare()
    // - settleExpense()
    // - withdraw()
    // - addMember()
    // - getBalance()
    // - hasAllPaid()
}
```

---

## The Week's Plan

**Today:**
1. ✅ Foundry setup
2. ✅ Design (you're reading this)
3. → Write `SplitExpense.sol` contract
4. → Write tests (cover all branches, edge cases)

**Tomorrow:**
1. Deploy to localhost with `anvil`
2. Test on Sepolia testnet
3. Build React frontend

**By end of weekend:**
1. Contract deployed + verified
2. Frontend working
3. README with architecture

---

## Questions to Ask Yourself Before We Code

1. **"Why do we need `mapping(uint => Expense)`?"** → So we can store multiple expenses, look them up by ID
2. **"Why is `paid` a mapping inside Expense?"** → So we can track how much *each person* paid toward that expense
3. **"Why withdraw() instead of auto-send?"** → So one person's failure doesn't block everyone
4. **"What if someone calls `withdraw()` twice in the same transaction?"** → `nonReentrant` guard prevents it
5. **"What if the math is wrong (e.g., 1000 / 4 = 250 with remainder)?"** → We'll need to handle remainders

---

## Ready?

You now understand:
- What problem we're solving
- How data flows through the contract
- What each function does and why
- Security patterns built in

Next: We write `src/SplitExpense.sol`. Every line will be explained.

Let me know when you're ready!
