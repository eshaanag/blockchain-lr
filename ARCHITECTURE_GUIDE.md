# Split-Expense Smart Contract: Architecture Teaching Guide

Welcome! This guide teaches you **production-grade smart contract patterns** by building a trustless group payment splitter. Even though it's "weekend-sized," we'll use industry practices that separate learning projects from deployed systems.

---

## 1. Project Structure & Tooling

### Why This Matters
Bad structure = scattered files, lost tests, accidental redeployments. Good structure = professional signal, repeatable processes, team collaboration.

### The Problem We're Solving
- ❌ **Remix browser IDE**: Fine to learn, but doesn't scale. No version control, no testing framework, everything is online.
- ❌ **Single `.sol` file with everything**: Tests, logic, helpers mixed together. Unmaintainable.
- ✅ **Local setup with Hardhat**: Compile locally, test with libraries, deploy with scripts, version control with Git.

### Folder Structure We'll Use
```
split-expense-contract/
├── contracts/              # ← Smart contracts only
│   ├── SplitExpense.sol   # Main contract
│   └── interfaces/        # Abstract interfaces (for extensibility)
├── test/                   # ← Test files
│   ├── SplitExpense.test.js
│   └── security.test.js   # Reentrancy, edge cases
├── scripts/                # ← One-off scripts
│   └── deploy.js          # Deployment script
├── deploy/                 # ← Deployment configs per network
│   ├── localhost.js
│   └── sepolia.js
├── hardhat.config.js       # Hardhat configuration
├── package.json            # Dependencies
└── .env.example            # Environment variables template (NEVER commit .env!)
```

### Key Tools Explained

#### **Hardhat** (Compiler + Local Blockchain)
```
What it does:
- Compiles Solidity → bytecode
- Runs a local Ethereum clone (for testing)
- Deploys contracts to networks
```
**Command examples:**
```bash
npx hardhat compile          # Compile contracts → build/ folder
npx hardhat test             # Run tests
npx hardhat node             # Start local blockchain
npx hardhat run scripts/deploy.js --network sepolia  # Deploy to testnet
```

#### **OpenZeppelin Contracts** (Battle-Tested Code)
```
What it does:
- Provides audited, reusable Solidity code
- You import, not rewrite from scratch
```
**Why this matters:**
- ❌ "I'll write access control myself" → Audits find bugs, exploits happen
- ✅ "I'll use OpenZeppelin `Ownable`" → Used by thousands, security-reviewed, gas-optimized

**Examples we'll use:**
```solidity
import "@openzeppelin/contracts/access/Ownable.sol";        // Owner-only functions
import "@openzeppelin/contracts/security/ReentrancyGuard.sol"; // Reentrancy protection
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol"; // Safe token transfers
```

#### **Solhint** (Style + Security Linter)
Catches common mistakes before tests:
```bash
npx hardhat-solhint contracts/   # Checks for style issues & known patterns
```

#### **Git from Commit One**
```
Why:
- Every change is tracked (you can revert if needed)
- Commit messages tell the story: "Add reentrancy guard" > "fix stuff"
- Production signal: "This person uses version control"

Pattern:
git commit -m "feat: add SplitExpense contract structure"
git commit -m "test: add deposit validation tests"
git commit -m "security: add ReentrancyGuard to withdraw"
```

---

## 2. Contract Architecture Patterns

### Core Principle: "Checks-Effects-Interactions" (CEI)
This is **the** pattern that prevents reentrancy and state corruption.

#### What is Reentrancy?
A malicious contract tricks yours into running a function twice in one transaction.

**Bad pattern (VULNERABLE):**
```solidity
function withdraw(uint amount) public {
    uint balance = balances[msg.sender];
    require(balance >= amount);
    
    (bool success, ) = msg.sender.call{value: amount}("");  // ← Send money
    require(success);
    
    balances[msg.sender] -= amount;                          // ← Update balance (TOO LATE!)
    // Reentrancy attack: malicious contract re-enters here
}
```

Why it's bad:
1. You send money first
2. The recipient's code runs (they control this!)
3. They can call `withdraw` again before line 4 executes
4. The balance is still high, so they get paid again

**Good pattern (CEI - Checks-Effects-Interactions):**
```solidity
function withdraw(uint amount) public {
    // CHECKS: validate state before any changes
    uint balance = balances[msg.sender];
    require(balance >= amount, "Insufficient balance");
    
    // EFFECTS: update state first
    balances[msg.sender] -= amount;
    
    // INTERACTIONS: external calls last (call, send, transfer)
    (bool success, ) = msg.sender.call{value: amount}("");
    require(success);
}
```

Why it works:
1. You deduct the balance first
2. Then you send money
3. If they re-enter, `balance >= amount` fails (already deducted)

---

### Pull Over Push Payments

**Problem:** Your contract needs to pay 5 people. What if one address fails?

**Bad approach (PUSH):**
```solidity
function distributeFunds(address[] memory recipients, uint[] memory amounts) public {
    for (uint i = 0; i < recipients.length; i++) {
        (bool success, ) = recipients[i].call{value: amounts[i]}("");
        require(success);  // ← If person 3 fails, persons 4-5 never get paid!
    }
}
```

**Good approach (PULL):**
```solidity
// Contract stores ETH owed to each person
mapping(address => uint) public owed;

function deposit(address[] memory recipients, uint[] memory amounts) public payable {
    // Just record who's owed what
    for (uint i = 0; i < recipients.length; i++) {
        owed[recipients[i]] += amounts[i];
    }
}

function withdraw() public {
    // Users pull their own money
    uint amount = owed[msg.sender];
    require(amount > 0, "Nothing owed to you");
    
    owed[msg.sender] = 0;  // Clear first (CEI pattern)
    (bool success, ) = msg.sender.call{value: amount}("");
    require(success);
}
```

**Why pull is better:**
- One person's failed withdrawal doesn't block others
- Users have control over when they withdraw
- No way for the contract to get stuck
- (OpenZeppelin has `PullPayment` for this)

---

### Fail Loudly and Early

**Bad (hides the real problem):**
```solidity
function deposit(uint amount) public {
    // ... 50 lines of logic ...
    // Deep in the function:
    require(amount > 0, "Amount must be positive");
}
```

**Good (fail at the start):**
```solidity
function deposit(uint amount) public {
    require(amount > 0, "Amount must be positive");
    require(amount <= MAX_DEPOSIT, "Amount too large");
    
    // ... rest of logic ...
}
```

**Why:**
- Easy to audit ("all requirements are at the top")
- Saves gas (fail early = less computation)
- Prevents partial state updates

---

### Emit Events for Every State Change

Events are **logs** that the blockchain records permanently. They're how frontends, indexers, and auditors track what happened.

```solidity
event Deposit(address indexed user, uint amount);
event Withdraw(address indexed user, uint amount);
event SplitCreated(uint indexed splitId, address[] members, uint totalAmount);

function deposit() public payable {
    balances[msg.sender] += msg.value;
    emit Deposit(msg.sender, msg.value);  // ← Always emit when state changes
}
```

**Why:**
- Frontend listens to events: "Hey, I got paid!"
- Indexers (like Etherscan) record all events
- Auditors can reconstruct the history
- No events = no transparency

---

### Upgradeable vs. Immutable Decision

**Immutable (our choice for this project):**
```
Pros:
✅ Users trust it more ("code can't change")
✅ Much simpler (no proxy logic)
✅ Cheaper gas

Cons:
❌ Bugs can't be fixed (only redeploy)
```

**Upgradeable (for larger systems):**
```
Pros:
✅ Can fix bugs

Cons:
❌ Much more complex (proxy pattern, storage layout concerns)
❌ Users have to trust you won't rug them
❌ Extra attack surface (proxy vulnerabilities)
```

**For this project:** Immutable. We'll test thoroughly, get it right the first time, and move on.

---

## 3. Testing Strategy (The Real Differentiator)

### The Spectrum

❌ **Prototype:** "Ran it once, it worked"  
⚠️ **Good:** "Happy path tests pass"  
✅ **Production:** "All branches tested, including failures, edge cases, and attack scenarios"

### What "100% Branch Coverage" Means

```solidity
function settleExpense(uint expenseId) public {
    require(expenses[expenseId].active, "Not active");      // Branch 1: true
    require(msg.sender == expenses[expenseId].initiator);   // Branch 2: true
    require(allMembersPaid(expenseId), "Not all paid");     // Branch 3: true
    
    expenses[expenseId].active = false;
    emit ExpenseSettled(expenseId);
}
```

**100% coverage tests:**
```javascript
// Branch 1: Pass (expense is active)
test("settleExpense when active", () => {...})

// Branch 1: Fail (expense already settled)
test("settleExpense fails if not active", () => {...})

// Branch 2: Pass (msg.sender is initiator)
test("settleExpense passes if caller is initiator", () => {...})

// Branch 2: Fail (caller is not initiator)
test("settleExpense fails if not initiator", () => {...})

// Branch 3: Pass (all members paid)
test("settleExpense passes when all paid", () => {...})

// Branch 3: Fail (someone hasn't paid)
test("settleExpense fails if someone hasn't paid", () => {...})
```

**Coverage metric:** Does your test suite exercise every `if`, `require`, and `revert` path?

### Fuzz Testing (The "Chaos Monkey")

Normal tests: "I'll test input = 100, 1000, 10000"  
Fuzz tests: Random inputs 10,000 times. Find edge cases you didn't think of.

**Foundry example:**
```solidity
function testFuzz_depositWithRandomAmounts(uint amount) public {
    vm.assume(amount > 0 && amount < type(uint256).max);
    
    splitExpense.deposit(amount);
    assert(splitExpense.balances(address(this)) == amount);
}
```

Foundry runs this with random `amount` values, looking for any that crash your contract.

### Reentrancy Attack Test

Prove you're defended, don't assume it:

```javascript
test("withdraw prevents reentrancy attack", async () => {
    // Deploy a malicious contract that tries to re-enter
    const attacker = await MaliciousAttacker.deploy(splitExpense.address);
    
    // Fund the attacker
    await splitExpense.deposit({value: ethers.utils.parseEther("1")});
    
    // Try to drain the contract with reentrancy
    await expect(attacker.attack()).to.be.revertedWith("Reentrancy Guard");
});
```

This proves: "I tested the attack, and it failed (as intended)."

---

## 4. Security Tooling

### Slither (Automatic Vulnerability Scanner)
```bash
pip install slither-analyzer
slither contracts/SplitExpense.sol
```

**Example output:**
```
SplitExpense.sol:45:5: Re-entrancy vulnerability
    → calls msg.sender.call() before updating state
```

**Runtime:** ~5 minutes. Catches ~50% of common bugs automatically.

---

### SWC Registry Checklist
[SWC = Smart Contract Weakness Classification]

Go through your contract against these:
- **SWC-101: Reentrancy** — Do you update state before external calls?
- **SWC-103: Floating Pragma** — Does your `.sol` file specify version? (`pragma solidity ^0.8.0;`)
- **SWC-104: Unchecked Math** — Are you using Solidity 0.8+ (auto overflow/underflow checks)?
- **SWC-107: Delegatecall to Untrusted Contract** — Do you call external contracts safely?
- **SWC-113: Unprotected Ether Withdrawal** — Can anyone drain the contract?

Self-audit each one in your code.

---

### Peer Review
Post on r/ethdev or ask a friend:
> "Hi, I built a split-expense escrow contract. Can you spot obvious bugs?"

A second set of eyes = massive value.

---

## 5. Deployment & CI (Continuous Integration)

### GitHub Actions: "Proof It Works"

Before each push, automatically:
1. Run all tests
2. Check coverage
3. Run Slither

```yaml
# .github/workflows/test.yml
name: Test & Security

on: [push, pull_request]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - uses: actions/setup-node@v3
      - run: npm install
      - run: npx hardhat test
      - run: npx hardhat coverage
      - run: slither contracts/
```

**This says:** "I don't deploy broken code. Tests pass, coverage is measured, security scan passes."

---

### Idempotent Deployment Scripts

**Bad (one-off, error-prone):**
```javascript
// deploy.js — hand-run once
const contract = await SplitExpense.deploy();
console.log("Deployed to", contract.address);
```

Problems:
- Did you save the address?
- Did you verify on Etherscan?
- What if it partially fails?

**Good (idempotent, logged, repeatable):**
```javascript
// Using hardhat-deploy
module.exports = async ({ getNamedAccounts, deployments }) => {
  const { deploy } = deployments;
  const { deployer } = await getNamedAccounts();
  
  const result = await deploy('SplitExpense', {
    from: deployer,
    log: true,
    skipIfAlreadyDeployed: true,
  });
  
  console.log(`SplitExpense deployed to ${result.address}`);
};
```

**Benefits:**
- Idempotent: Run 10 times, same result
- Logged: Timestamp, gas, address all saved
- Repeatable: Anyone can deploy the same way

---

### Source Verification on Etherscan

After deploying, run:
```bash
npx hardhat verify --network sepolia <deployed-address> <constructor-args>
```

This uploads your source code to Etherscan, so anyone can:
- Read the actual code (not just trust you)
- Verify it matches the bytecode on-chain
- Use the GUI to interact with your contract

---

## 6. Frontend Architecture

### The Problem
```javascript
// Bad: scattered, hardcoded
const CONTRACT_ADDRESS = "0x1234...";  // What network? Outdated?
const ABI = [ /* huge manual copy-paste */ ];

async function sendMoney() {
  const web3 = new Web3(window.ethereum);
  // ... 50 lines of ethers.js calls mixed with React state
}
```

### The Solution: Config Files + wagmi + viem

**Step 1: Config File (per network)**
```typescript
// config/contracts.ts
export const CONTRACTS = {
  localhost: {
    SplitExpense: "0x5FbDB2315678afccb333f8a9c45b65d30d633408d",
  },
  sepolia: {
    SplitExpense: "0xABCD...",
  },
  mainnet: {
    SplitExpense: "0xEF01...",
  },
};

export { SplitExpenseABI } from "../artifacts/contracts/SplitExpense.sol/SplitExpense.json";
```

Pull address + ABI from config, never hardcode.

**Step 2: wagmi + viem (Modern React Hooks)**

Instead of raw ethers.js scattered everywhere:
```typescript
import { useAccount, useContractWrite } from "wagmi";
import { parseEther } from "viem";

function DepositButton() {
  const { address } = useAccount();
  const { write: deposit } = useContractWrite({
    address: CONTRACTS[network].SplitExpense,
    abi: SplitExpenseABI,
    functionName: "deposit",
  });
  
  return (
    <button onClick={() => deposit({ args: [parseEther("1")] })}>
      Deposit 1 ETH
    </button>
  );
}
```

**Why wagmi:**
- Hooks manage wallet connection, network switching, transaction state
- Cleaner React component logic
- Built-in loading/error states

---

### Handle Real Failure States

**Bad:** Assume everything works  
**Good:** Handle every failure mode

```typescript
async function handleDeposit(amount: string) {
  // 1. User hasn't connected wallet
  if (!address) {
    showError("Connect wallet first");
    return;
  }
  
  // 2. User is on wrong chain
  if (chain?.id !== SEPOLIA_CHAIN_ID) {
    showError("Switch to Sepolia network");
    return;
  }
  
  // 3. User rejects transaction in MetaMask
  try {
    await deposit({ args: [parseEther(amount)] });
  } catch (err) {
    if (err.code === "ACTION_REJECTED") {
      showError("You rejected the transaction");
    } else {
      showError("Transaction failed: " + err.message);
    }
    return;
  }
  
  // 4. Show pending state
  setPending(true);
  await waitForTransactionReceipt(txHash);
  setPending(false);
  showSuccess("Deposited!");
}
```

This handles:
✅ No wallet connected  
✅ Wrong network  
✅ User rejection  
✅ Transaction failure  
✅ Pending UI state  

---

## 7. Documentation (The Glue)

### Why README Matters
Evaluators often read README before code. It tells the story:
- "What problem does this solve?"
- "How do I run it?"
- "Where is it deployed?"
- "What are the known limitations?"

### Template Structure

```markdown
# Split Expense - Trustless Group Payment Splitter

## Overview
Solves: Rent disputes, trip cost splitting, group subscriptions.
How: Smart contract holds funds, splits per rules, releases when conditions met.

## Architecture Diagram
[ASCII or SVG showing: User A deposits → Contract holds → Contract releases → User B withdraws]

## How to Run Tests
npm install
npx hardhat test
npx hardhat coverage

## Deployment
- Sepolia (testnet): 0xABCD...
  - Verify: https://sepolia.etherscan.io/address/0xABCD
- Mainnet: Not yet

## Known Limitations
- Can't remove members once added (intentional, for simplicity)
- Requires all members to pay in same token (no multi-token splits yet)
- Admin is centralized (not a DAO, intentional)

## Security
- ✅ Reentrancy guard (OpenZeppelin ReentrancyGuard)
- ✅ Pull payment pattern (users withdraw, contract doesn't push)
- ✅ 100% test coverage
- ✅ Passed Slither scan
- ⚠️ Not audited (for educational purposes)
```

---

## Summary: The Production Checklist

Before you say "it's done":

- [ ] **Structure:** Separate contracts/, test/, scripts/, deploy/ folders
- [ ] **Imports:** Using OpenZeppelin, not reinventing access control
- [ ] **Patterns:** CEI (Checks-Effects-Interactions) throughout
- [ ] **Payments:** Pull pattern (users withdraw, not push)
- [ ] **Events:** Every state change emits an event
- [ ] **Tests:** 100% branch coverage, including failures
- [ ] **Fuzz:** At least one fuzz test
- [ ] **Reentrancy:** Explicit test proving your guard works
- [ ] **Security:** Slither passes, SWC checklist completed
- [ ] **CI:** GitHub Actions runs tests on every push
- [ ] **Deploy:** Hardhat-deploy idempotent script
- [ ] **Verify:** Source verified on Etherscan
- [ ] **Frontend:** Config file, wagmi hooks, real error handling
- [ ] **Docs:** README with architecture, deploy info, limitations

---

## Next Steps

You're now ready to:
1. Set up the Hardhat project (we'll do this together)
2. Write the SplitExpense contract using these patterns
3. Build comprehensive tests (covering all branches)
4. Deploy to Sepolia testnet
5. Build the React frontend

Let me know when you're ready to start building! We'll take it step-by-step.
