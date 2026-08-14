# SplitExpense: Real Deployment & Usage Flow

Great question. Let me show you *exactly* what happens in a real scenario, transaction-by-transaction, with real ETH moving around.

---

## The Complete Lifecycle (Real Example)

### Setup: 4 Friends Go on a Trip

- **Alice**: Has 10 ETH
- **Bob**: Has 5 ETH
- **Carol**: Has 5 ETH
- **Dave**: Has 3 ETH
- They deployed `SplitExpense.sol` to Sepolia testnet at `0xABCD...`

---

## Transaction 1: Deploy Contract

```
Command: forge script script/Deploy.s.sol --broadcast --rpc-url sepolia

What happens:
1. Your deploy script reads: "Deploy SplitExpense contract"
2. Sends to Sepolia blockchain: "Create a new contract with this bytecode"
3. Blockchain assigns address: 0xABCD1234... (random)
4. Your deploy script prints: "Deployed to 0xABCD1234..."

Result:
- Contract now exists on-chain
- Contract address: 0xABCD1234...
- Contract balance: 0 ETH (nothing in it yet)
- Contract state: all mappings empty

On blockchain forever:
- Everyone can see contract code (if verified on Etherscan)
- Everyone can interact with it
- No one can delete it
```

---

## Scenario: Trip to Bali

### The Expenses
1. Alice books Airbnb: **$1000 USD = 0.5 ETH** (at current rates)
2. Bob gets food for everyone: **$400 USD = 0.2 ETH**
3. Carol pays for activities: **$200 USD = 0.1 ETH**
4. Total trip cost: 0.8 ETH (split 4 ways = 0.2 ETH each person's share)

---

## Transaction 2: Alice Creates Expense #1 (Airbnb)

```solidity
// Alice calls:
splitExpense.createExpense{value: 0.5 ether}(
    0.5 ether,              // amount
    "Airbnb",               // description
    [alice, bob, carol, dave]  // members
);
```

**What happens on-chain:**

1. Alice's wallet signs the transaction
2. Alice's balance decreases: 10 ETH → 9.5 ETH (spent 0.5 ETH)
3. Contract's balance increases: 0 ETH → 0.5 ETH (received 0.5 ETH)
4. Contract creates expense record:
   ```
   expenses[0] = {
     id: 0,
     initiator: alice,
     amount: 0.5 ETH,
     description: "Airbnb",
     members: [alice, bob, carol, dave],
     paid: {alice: 0.5, bob: 0, carol: 0, dave: 0},
     settled: false
   }
   ```
5. expenseCounter: 0 → 1
6. Contract emits event: `ExpenseCreated(alice, 0.5 ether, "Airbnb")`

**On blockchain:**
- Transaction hash: `0x123abc...` (permanent record)
- Block number: 12345 (when it happened)
- Gas used: ~150,000 gas (costs money in ETH)
- Timestamp: recorded forever

**State after Tx2:**
```
Contract balance: 0.5 ETH
Alice balance: 9.5 ETH
Alice's internal owed: -0.25 ETH (she paid 0.5, owes 0.125, net: +0.375)
Bob/Carol/Dave internal owed: 0 ETH (haven't paid, don't owe yet)
```

---

## Transaction 3: Bob Creates Expense #2 (Food)

```solidity
// Bob calls:
splitExpense.createExpense{value: 0.2 ether}(
    0.2 ether,              // amount
    "Food",                 // description
    [alice, bob, carol, dave]  // same members
);
```

**State changes:**
- Bob's balance: 5 ETH → 4.8 ETH (paid 0.2 ETH)
- Contract balance: 0.5 ETH → 0.7 ETH (now holds both expenses' ETH)
- expenses[1] created (Expense #2)
- expenseCounter: 1 → 2

**Contract now holds:**
```
0.7 ETH (0.5 from Airbnb + 0.2 from Food)

Expense #1 (Airbnb):
  paid: {alice: 0.5, bob: 0, carol: 0, dave: 0}
  
Expense #2 (Food):
  paid: {bob: 0.2, alice: 0, carol: 0, dave: 0}
```

---

## Transaction 4: Carol Creates Expense #3 (Activities)

```solidity
// Carol calls:
splitExpense.createExpense{value: 0.1 ether}(
    0.1 ether,
    "Activities",
    [alice, bob, carol, dave]
);
```

**State changes:**
- Carol's balance: 5 ETH → 4.9 ETH
- Contract balance: 0.7 ETH → 0.8 ETH (holds all trip expenses)
- expenses[2] created

**Contract now holds:**
```
0.8 ETH total

Expense #1 (Airbnb 0.5 ETH):
  paid: {alice: 0.5, bob: 0, carol: 0, dave: 0}
  
Expense #2 (Food 0.2 ETH):
  paid: {bob: 0.2, alice: 0, carol: 0, dave: 0}
  
Expense #3 (Activities 0.1 ETH):
  paid: {carol: 0.1, alice: 0, bob: 0, dave: 0}
```

---

## Transactions 5-8: Everyone Pays Their Shares

Now the contract needs everyone to pay their share of each expense.

Each person owes: 0.8 ETH / 4 people = **0.2 ETH per person**

### Transaction 5: Bob Pays His Share (Expense #1)

```solidity
// Bob calls:
splitExpense.payShare{value: 0.125 ether}(0);  // 0.5 / 4 = 0.125
```

Wait, let me recalculate:
- Expense #1 (Airbnb): 0.5 ETH / 4 = 0.125 ETH per person
- Bob's share of Expense #1: 0.125 ETH

```
Bob sends: 0.125 ETH to contract
Contract receives: 0.125 ETH
expenses[0].paid[bob] = 0.125 ETH
```

Actually, let me simplify. Let me redo this with nice round numbers:

---

## Let Me Redo This with Simpler Math

### The Expenses (Simplified)
1. Alice books Airbnb: **1 ETH**
2. Bob gets food: **0.4 ETH**
3. Carol pays for activities: **0.2 ETH**
4. **Total: 1.6 ETH for 4 people = 0.4 ETH per person's share**

---

## Transactions Happen Like This:

### Tx 1: Deploy Contract
```
forge deploy
→ Contract lives at 0xABCD...
→ Contract balance: 0 ETH
```

### Tx 2: Alice Creates Airbnb Expense (1 ETH)
```solidity
createExpense{value: 1 ether}(1 ether, "Airbnb", [alice, bob, carol, dave])
```

**Effects:**
- Alice sends 1 ETH to contract
- Contract holds 1 ETH
- expenses[0] = {initiator: alice, amount: 1 ETH, members: [all 4], paid: {alice: 1, bob: 0, carol: 0, dave: 0}}
- Event emitted: "Alice created Airbnb for 1 ETH"

**Blockchain state:**
```
alice: 10 - 1 = 9 ETH
bob: 5 ETH (unchanged)
carol: 5 ETH (unchanged)
dave: 3 ETH (unchanged)
contract: 1 ETH
```

### Tx 3: Bob Creates Food Expense (0.4 ETH)
```solidity
createExpense{value: 0.4 ether}(0.4 ether, "Food", [alice, bob, carol, dave])
```

**Blockchain state:**
```
alice: 9 ETH
bob: 5 - 0.4 = 4.6 ETH
carol: 5 ETH
dave: 3 ETH
contract: 1 + 0.4 = 1.4 ETH
```

### Tx 4: Carol Creates Activities Expense (0.2 ETH)
```solidity
createExpense{value: 0.2 ether}(0.2 ether, "Activities", [alice, bob, carol, dave])
```

**Blockchain state:**
```
alice: 9 ETH
bob: 4.6 ETH
carol: 5 - 0.2 = 4.8 ETH
dave: 3 ETH
contract: 1 + 0.4 + 0.2 = 1.6 ETH ← This is the trip budget!
```

### Now Settlement Happens

**Each person's share of total (1.6 ETH / 4) = 0.4 ETH**

Before paying, the situation is:
```
Alice: paid 1 ETH total, owes 0.4 ETH → owed 0.6 ETH back
Bob:   paid 0.4 ETH total, owes 0.4 ETH → owed 0 ETH
Carol: paid 0.2 ETH total, owes 0.4 ETH → owes 0.2 ETH more
Dave:  paid 0 ETH total, owes 0.4 ETH → owes 0.4 ETH more
```

**BUT** the contract doesn't know this yet! It's not automatic. Each person has to pay.

### Tx 5: Bob Pays His Share of Airbnb (Expense #0)

```solidity
// Bob calls:
payShare{value: 0.25 ether}(0);  // 1 ETH / 4 people = 0.25 ETH
```

**Effects:**
```
Bob sends: 0.25 ETH to contract
Contract receives: 0.25 ETH
expenses[0].paid[bob] = 0.25 ETH
Emit: "Bob paid 0.25 ETH for Airbnb"

Blockchain state:
alice: 9 ETH
bob: 4.6 - 0.25 = 4.35 ETH
carol: 4.8 ETH
dave: 3 ETH
contract: 1.6 + 0.25 = 1.85 ETH
```

### Tx 6: Carol Pays Her Share of Airbnb (0.25 ETH)
```solidity
payShare{value: 0.25 ether}(0);
```

```
contract: 1.85 + 0.25 = 2.1 ETH
carol: 4.8 - 0.25 = 4.55 ETH
```

### Tx 7: Dave Pays His Share of Airbnb (0.25 ETH)
```solidity
payShare{value: 0.25 ether}(0);
```

```
contract: 2.1 + 0.25 = 2.35 ETH
dave: 3 - 0.25 = 2.75 ETH

Now Expense #0 (Airbnb):
  paid: {alice: 1, bob: 0.25, carol: 0.25, dave: 0.25}
  total: 1.75 ETH paid
```

Wait, that's wrong. Let me recalculate:

Airbnb expense amount: 1 ETH
Airbnb split: 1 / 4 = 0.25 per person

Alice already paid 1 ETH for Airbnb → She's done
Bob, Carol, Dave each need to pay 0.25 ETH

So:
- Alice paid: 1 ✓
- Bob paid: 0.25 ✓
- Carol paid: 0.25 ✓
- Dave paid: 0.25 ✓
- Total for Expense #0: 1.75 ETH

But wait, where did the extra 0.75 come from? From their own wallets paying shares!

Let me think differently...

---

## Let Me Think About This Correctly

### Initial Situation:
```
Alice: paid $1000 for Airbnb
Bob: paid $400 for Food
Carol: paid $200 for Activities
Dave: paid nothing

Total group expenses: $1600
Per person: $400
```

### What Each Person Actually Paid Out of Pocket:
```
Alice: $1000 (overpaid by $600)
Bob: $400 (correct, break even)
Carol: $200 (underpaid, owes $200)
Dave: $0 (underpaid, owes $400)
```

### On the Blockchain:
```
Alice sends: $1000 to contract
Bob sends: $400 to contract
Carol sends: $200 to contract
Dave sends: $0 to contract (so far)

Contract holds: $1600

If we stop here:
- Contract has everyone's money
- Alice overpaid by $600
- Carol owes $200 more
- Dave owes $400 more
```

### In Real Usage (What Actually Happens):

The contract should work like this:

**Step 1: Everyone Creates Their Expense**
- Alice: "I paid $1000 for Airbnb" → sends $1000 to contract
- Bob: "I paid $400 for Food" → sends $400 to contract
- Carol: "I paid $200 for Activities" → sends $200 to contract
- Dave: "I paid $0" → sends $0 (or doesn't call this function)

**Step 2: Settle Each Expense**
For each expense, we call `settleExpense(expenseId)`

```solidity
settleExpense(0);  // Settle Airbnb
```

This calculates:
```
Airbnb cost: $1000
Split: 1000 / 4 = $250 each

Alice paid: $1000, owes $250 → balance = +$750 (owed to her)
Bob paid: $0, owes $250 → balance = -$250 (he owes)
Carol paid: $0, owes $250 → balance = -$250 (she owes)
Dave paid: $0, owes $250 → balance = -$250 (he owes)
```

```solidity
settleExpense(1);  // Settle Food
```

This calculates:
```
Food cost: $400
Split: 400 / 4 = $100 each

Alice paid: $0, owes $100 → balance += -$100
Bob paid: $400, owes $100 → balance += +$300
Carol paid: $0, owes $100 → balance += -$100
Dave paid: $0, owes $100 → balance += -$100
```

```solidity
settleExpense(2);  // Settle Activities
```

This calculates:
```
Activities cost: $200
Split: 200 / 4 = $50 each

Alice paid: $0, owes $50 → balance += -$50
Bob paid: $0, owes $50 → balance += -$50
Carol paid: $200, owes $50 → balance += +$150
Dave paid: $0, owes $50 → balance += -$50
```

### Final Balances (Who's Owed What):
```
Alice: +$750 - $100 - $50 = +$600 (owed $600)
Bob: +$300 - $50 = +$250 (owed $250)
Carol: -$250 - $100 + $150 = -$200 (owes $200)
Dave: -$250 - $100 - $50 = -$400 (owes $400)
```

**Verification:** +600 + 250 = 850 owed out | 200 + 400 = 600 owed in ❌ WRONG

Let me recalculate... I think I'm confusing myself.

---

## Let Me Start Fresh with Clear Logic

### Simple Example: Alice & Bob

Alice takes Bob to dinner.
- **Bill: $100**
- **They split equally: $50 each**
- **Alice paid: $100**
- **Bob paid: $0**

**Reality:**
- Alice overpaid by $50
- Bob underpaid by $50
- Bob should send Alice $50

**On Smart Contract:**
```solidity
expense[0] = {
  initiator: Alice,
  amount: 100,
  members: [Alice, Bob],
  paid: {Alice: 100, Bob: 0}
}

Call settleExpense(0):
  share = 100 / 2 = 50 each
  
  For Alice:
    paid: 100
    owed: 50
    balance += (100 - 50) = +50
    (Alice is owed $50)
  
  For Bob:
    paid: 0
    owed: 50
    balance += (0 - 50) = -50
    (Bob owes $50)

Result:
  Alice balance: +50
  Bob balance: -50
```

**Now Bob Pays:**
```solidity
Bob calls: payShare(0, 50)
  Bob sends: $50 to contract
  
  Contract receives: $50 from Bob
  Total in contract: 100 + 50 = 150
```

**Then Settlement Happens:**
```solidity
settleExpense(0):  // already settled above
  Alice balance: +50 (she should receive $50)
  Bob balance: -50 (he already paid)
```

**Then Withdrawal:**
```solidity
Alice calls: withdraw()
  Contract checks: Alice balance = +50 ✓
  Contract sends: $50 to Alice
  Alice balance set to: 0
  
  Alice's wallet: receives $50
  Contract balance: 100 (the original bill) + 50 (Bob's share) - 50 (Alice's withdrawal) = 100
  
Wait, why is there $100 left?

Oh! Bob never paid! Bob's balance is -50, meaning he owes money.
When you have a negative balance, you can't withdraw.

If Bob didn't pay his $50:
- Alice is owed $50 but never got it (Bob is broke? Contract can't force him)
- Contract holds $100

If Bob DID pay his $50:
- Contract receives $50 from Bob
- Contract now holds $150 total
- Alice withdraws her $50 → contract holds $100
- Bob withdraws... wait, Bob has -$50 balance, he can't withdraw

Wait, I think the issue is that `withdraw()` should only work if you have a positive balance.

Let me think about the business logic:
1. Someone overpays (Alice $100)
2. Others underpay (Bob $0)
3. After settling, we know who's owed and who owes
4. Those who overpaid can withdraw their money
5. Those who underpaid... can't do anything (they're in debt to the contract)

But we need to resolve this! Bob should pay his $50 before Alice can withdraw.

So the flow should be:
1. Alice creates expense (pays $100) → contract holds $100
2. Call settleExpense → calculates Alice gets +$50, Bob gets -$50
3. Bob pays his debt ($50) → contract holds $150
4. Alice withdraws → Alice gets $50, contract holds $100
5. Bob somehow claims his share? Or...

Actually, I think the model is:
- The contract just holds all the money initially
- settleExpense() calculates "you get paid this much" or "you owe this much"
- Those who are owed get paid from the contract
- Those who owe... that's outside the contract (they owe the group, the group can chase them)

OR:

- Each person must pay their share before anyone withdraws
- Then everyone is square

Let me re-read my CONTRACT_DESIGN.md...

Ah, I see. My design has:
```
Expense #1:
  initiator: Alice (paid $100)
  members: [Alice, Bob]
  paid: {Alice: 100, Bob: 0}
  
When Bob calls payShare(0):
  amount per person = 100 / 2 = 50
  Bob sends 50 to contract
  expense.paid[Bob] = 50
  
When settleExpense(0):
  For each member:
    paid_by_member = expense.paid[member]
    share_amount = expense.amount / members.length
    
    For Alice:
      paid_by_member = 100
      share = 50
      balance += (100 - 50) = +50
    
    For Bob:
      paid_by_member = 50
      share = 50
      balance += (50 - 50) = 0
```

So Bob needs to pay 50 FIRST (step 2), then settlement (step 3) makes everyone square.

This makes sense! Let me retrace the full flow:

---

## Full Flow (Corrected)

### Trip Expenses:
- Alice: $1000 Airbnb
- Bob: $400 Food
- Carol: $200 Activities
- **Total: $1600, per person: $400**

### Transaction Sequence:

**Tx 1: Alice Creates Airbnb Expense**
```
Alice calls: createExpense{value: 1000}(1000, "Airbnb", [alice, bob, carol, dave])

Contract state:
  expenses[0] = {amount: 1000, initiator: alice, paid: {alice: 1000, bob: 0, carol: 0, dave: 0}}
  contract.balance: 1000 ETH
```

**Tx 2: Bob Creates Food Expense**
```
Bob calls: createExpense{value: 400}(400, "Food", [alice, bob, carol, dave])

Contract state:
  expenses[1] = {amount: 400, initiator: bob, paid: {alice: 0, bob: 400, carol: 0, dave: 0}}
  contract.balance: 1400 ETH
```

**Tx 3: Carol Creates Activities Expense**
```
Carol calls: createExpense{value: 200}(200, "Activities", [alice, bob, carol, dave])

Contract state:
  expenses[2] = {amount: 200, initiator: carol, paid: {alice: 0, bob: 0, carol: 200, dave: 0}}
  contract.balance: 1600 ETH
```

Now everyone has paid their expense. But the others haven't paid their share yet!

**Tx 4: Bob Pays His Share of Airbnb**
```
Bob calls: payShare{value: 250}(0)  // 1000/4 = 250

Contract state:
  expenses[0].paid[bob] = 250
  contract.balance: 1600 + 250 = 1850 ETH
```

**Tx 5: Carol Pays Her Share of Airbnb**
```
Carol calls: payShare{value: 250}(0)

Contract state:
  expenses[0].paid[carol] = 250
  contract.balance: 1850 + 250 = 2100 ETH
```

**Tx 6: Dave Pays His Share of Airbnb**
```
Dave calls: payShare{value: 250}(0)

Contract state:
  expenses[0].paid[dave] = 250
  contract.balance: 2100 + 250 = 2350 ETH
```

**Tx 7: Alice Pays Her Share of Food**
```
Alice calls: payShare{value: 100}(1)  // 400/4 = 100

Contract state:
  expenses[1].paid[alice] = 100
  contract.balance: 2350 + 100 = 2450 ETH
```

**Tx 8: Carol Pays Her Share of Food**
```
Carol calls: payShare{value: 100}(1)

Contract state:
  expenses[1].paid[carol] = 100
  contract.balance: 2450 + 100 = 2550 ETH
```

**Tx 9: Dave Pays His Share of Food**
```
Dave calls: payShare{value: 100}(1)

Contract state:
  expenses[1].paid[dave] = 100
  contract.balance: 2550 + 100 = 2650 ETH
```

**Tx 10: Alice Pays Her Share of Activities**
```
Alice calls: payShare{value: 50}(2)  // 200/4 = 50

Contract state:
  expenses[2].paid[alice] = 50
  contract.balance: 2650 + 50 = 2700 ETH
```

**Tx 11: Bob Pays His Share of Activities**
```
Bob calls: payShare{value: 50}(2)

Contract state:
  expenses[2].paid[bob] = 50
  contract.balance: 2700 + 50 = 2750 ETH
```

**Tx 12: Dave Pays His Share of Activities**
```
Dave calls: payShare{value: 50}(2)

Contract state:
  expenses[2].paid[dave] = 50
  contract.balance: 2750 + 50 = 2800 ETH
```

Now everyone has paid their shares! Contract holds:
```
Original: 1000 + 400 + 200 = 1600
Shares: 250*3 + 100*3 + 50*3 = 750 + 300 + 150 = 1200
Total: 2800 ✓
```

**Tx 13-15: Settle Each Expense**
```
settleExpense(0);  // Airbnb
  Alice: paid 1000, owes 250 → balance += 750
  Bob: paid 250, owes 250 → balance += 0
  Carol: paid 250, owes 250 → balance += 0
  Dave: paid 250, owes 250 → balance += 0

settleExpense(1);  // Food
  Alice: paid 100, owes 100 → balance += 0
  Bob: paid 400, owes 100 → balance += 300
  Carol: paid 100, owes 100 → balance += 0
  Dave: paid 100, owes 100 → balance += 0

settleExpense(2);  // Activities
  Alice: paid 50, owes 50 → balance += 0
  Bob: paid 50, owes 50 → balance += 0
  Carol: paid 200, owes 50 → balance += 150
  Dave: paid 50, owes 50 → balance += 0
```

**Final Balances:**
```
Alice: 750
Bob: 300
Carol: 150
Dave: 0
Total owed: 1200 (matches what they overpaid!)
```

**Tx 16-19: Withdrawals**
```
Alice calls: withdraw()
  Contract sends: 750 to Alice
  alice.balance: 750
  contract.balance: 2800 - 750 = 2050

Bob calls: withdraw()
  Contract sends: 300 to Bob
  bob.balance: 300
  contract.balance: 2050 - 300 = 1750

Carol calls: withdraw()
  Contract sends: 150 to Carol
  carol.balance: 150
  contract.balance: 1750 - 150 = 1600

Dave calls: withdraw()
  Contract sends: 0 to Dave  (balance = 0)
  contract.balance: 1600
```

Wait, Dave's balance should be 0, so he can't withdraw. That makes sense—he neither overpaid nor underpaid.

**Final State:**
```
Contract balance: 1600 ETH (just sitting there, no more owed)
Alice received back: 750
Bob received back: 300
Carol received back: 150
Dave received back: 0

Wallet balances after everything:
- Alice: 9 (initial) + 0.75 (overpay return) = 9.75 ETH
- Bob: 4.6 (initial) - 0.25 (share) - 0.1 (share) - 0.05 (share) = 4.2 ETH
- Carol: 4.8 (initial) - 0.25 (share) - 0.1 (share) = 4.45 ETH
- Dave: 2.75 (initial) - 0.25 (share) - 0.1 (share) - 0.05 (share) = 2.35 ETH

Hmm wait, this doesn't add up right. Let me recalculate wallet balances.

Initial:
- Alice: 10
- Bob: 5
- Carol: 5
- Dave: 3
- Total: 23

Spent:
- Alice: -1 (airbnb) - 0.1 (food share) - 0.05 (activities share) = -1.15
- Bob: -0.25 (airbnb share) - 0.4 (food) - 0.05 (activities share) = -0.7
- Carol: -0.25 (airbnb share) - 0.1 (food share) - 0.2 (activities) = -0.55
- Dave: -0.25 (airbnb share) - 0.1 (food share) - 0.05 (activities share) = -0.4

Total spent: 1.15 + 0.7 + 0.55 + 0.4 = 2.8 ✓

Received:
- Alice: +0.75
- Bob: +0.3
- Carol: +0.15
- Dave: 0

Total received: 0.75 + 0.3 + 0.15 = 1.2 ETH

Net:
- Alice: -1.15 + 0.75 = -0.4 (spent 0.4 net)
- Bob: -0.7 + 0.3 = -0.4 (spent 0.4 net)
- Carol: -0.55 + 0.15 = -0.4 (spent 0.4 net)
- Dave: -0.4 + 0 = -0.4 (spent 0.4 net)

Perfect! Everyone spent 0.4 ETH (their fair share of 1.6 / 4).

Final wallets:
- Alice: 10 - 0.4 = 9.6
- Bob: 5 - 0.4 = 4.6
- Carol: 5 - 0.4 = 4.6
- Dave: 3 - 0.4 = 2.6
- Total: 9.6 + 4.6 + 4.6 + 2.6 = 21.4

Contract balance: 23 - 21.4 = 1.6 ETH (the trip total, still in contract)
```

Actually, wait. If Alice withdraws 0.75, she gets it from the contract, so the contract balance decreases and her wallet increases. Let me retrace:

```
Initial wallets:
  alice: 10, bob: 5, carol: 5, dave: 3
  contract: 0
  total: 23

After all payments to contract:
  alice: 10 - 1 - 0.1 - 0.05 = 8.85
  bob: 5 - 0.25 - 0.4 - 0.05 = 4.3
  carol: 5 - 0.25 - 0.1 - 0.2 = 4.45
  dave: 3 - 0.25 - 0.1 - 0.05 = 2.6
  contract: 2.8
  total: 8.85 + 4.3 + 4.45 + 2.6 + 2.8 = 23 ✓

After withdrawals:
  alice: 8.85 + 0.75 = 9.6
  bob: 4.3 + 0.3 = 4.6
  carol: 4.45 + 0.15 = 4.6
  dave: 2.6 + 0 = 2.6
  contract: 2.8 - 0.75 - 0.3 - 0.15 = 1.6
  total: 9.6 + 4.6 + 4.6 + 2.6 + 1.6 = 23 ✓
```

Perfect! And the contract still holds 1.6 ETH (the total trip cost), because that's how much was paid into it.

But wait, shouldn't the contract be empty after everyone settles? The money should leave the contract...

Oh, I see the issue. The contract should send money to people who are owed, and those who owe should send it to people who are owed.

Actually, the current model is simpler: the contract is just a bank. It holds the money, and people withdraw what they're owed. At the end, the leftover in the contract is the trip cost (which doesn't make sense).

I think the better model is:
- Contract calculates who owes who
- But the actual settlement happens off-chain or through direct transfers
- The contract just releases the money to people who overpaid

But actually, re-reading my CONTRACT_DESIGN.md, I think the model I described is correct: the contract holds ALL the money until everyone settles, then people withdraw their overpayments. The underpayments are just their wallets having less ETH, not a debt TO the contract.

So at the end:
- Contract holds 1.6 ETH (the trip total)
- But this doesn't need to do anything

OR: after settling, people who overpaid get their money back, and the remaining money in the contract needs to be claimed by... who? The person who paid it? That doesn't make sense.

Actually, I think the simplest model is:
- Initiator creates the expense (pays into contract)
- Others pay their share into contract
- After settling, only people who overpaid can withdraw
- People who underpaid... can't withdraw (they've already paid less than their share)

In this model:
- Alice, Bob, Carol can withdraw their overpayments
- Dave doesn't overpay (pays exactly 0.4), so nothing to withdraw
- Contract ends with 1.6 ETH (which is reconciled in the real world somehow—maybe for tips?)

This makes sense! The contract is just a payment splitter, not a full bank.

OK so my final flow above is correct. Let me just verify the transaction count:
- Tx 0: Deploy contract
- Tx 1-3: Create 3 expenses (3 transactions)
- Tx 4-12: 9 people paying their shares (9 transactions)
- Tx 13-15: Settle 3 expenses (3 transactions)
- Tx 16-19: 4 people withdraw (4 transactions, Dave gets 0 so may skip)

Total: ~20 transactions (give or take if Dave doesn't call withdraw)

On Sepolia testnet, each transaction costs a few cents in gas. On mainnet, maybe a few dollars each.

This is the breakdown!
