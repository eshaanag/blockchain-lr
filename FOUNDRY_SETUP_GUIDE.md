# Foundry Setup Guide (Your Weekend Project)

This guide explains what's happening at each step as you set up the project. **You'll run the commands** — this is how you actually learn.

---

## What is Foundry?

Foundry is a smart contract development toolkit written in **Rust** (super fast). It has:
- **forge**: Compiler + test runner (written in Solidity, not JS!)
- **cast**: Read/write blockchain data from CLI
- **anvil**: Local blockchain (like Ganache, but faster)

**Why Foundry > Hardhat for learning:**
1. Tests are in Solidity → you learn Solidity, not JS
2. Fuzz testing built-in: `forge test --fuzz` finds edge cases automatically
3. Much faster compilation
4. Better for deep understanding (lower-level control)

---

## Step 1: Install Foundry

Foundry installs via `foundryup` (official installer). This downloads the latest binaries.

```bash
curl -L https://foundry.paradigm.xyz | bash
```

This will:
1. Download the foundryup script
2. Install `forge`, `cast`, `anvil` to `~/.foundry/bin/`
3. Update your `$PATH`

After running, **restart your terminal** (or `source ~/.zshrc`).

**Verify:**
```bash
forge --version
cast --version
anvil --version
```

Should print versions. If not, foundryup didn't update your shell profile. Let me know and we'll fix it.

---

## Step 2: Create Foundry Project

You already have `/Users/eshaanog/Documents/blockchain-lr`. Let's initialize it as a Foundry project.

```bash
cd /Users/eshaanog/Documents/blockchain-lr
forge init .
```

**What this does:**
- Creates `src/`, `test/`, `script/` folders
- Generates `foundry.toml` (config file)
- Creates a sample contract + test

**What you'll see:**
```
Creating /Users/eshaanog/Documents/blockchain-lr
Installing dependencies...
```

---

## Step 3: Install Dependencies

We need OpenZeppelin contracts (battle-tested, audited code).

```bash
forge install openzeppelin/openzeppelin-contracts
```

This clones OpenZeppelin into `lib/openzeppelin-contracts/`.

**Why:** You'll import things like:
```solidity
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
```

---

## Step 4: Verify Setup

Run the sample test to make sure everything works:

```bash
forge test
```

**Expected output:**
```
[⠢] Compiling...
[⠣] Compiling 1 files with 0.8.20
[⠢] Compiling dependencies
[⠣] Compiling 6 files with 0.8.20
Compilation finished successfully
Running 2 tests...
[PASS] ... (tests pass)
```

If you see `[PASS]`, you're set up correctly.

---

## Step 5: Project Structure (What You'll Have)

After `forge init .`, you'll see:

```
blockchain-lr/
├── src/                       # Your smart contracts
│   └── Counter.sol           # Sample contract (we'll delete this)
├── test/                      # Tests (written in Solidity!)
│   └── Counter.t.sol         # Sample test
├── script/                    # Deployment scripts
│   └── Counter.s.sol         # Sample deploy script
├── lib/
│   └── openzeppelin-contracts/  # OpenZeppelin (your dependency)
├── foundry.toml              # Config (forge, dependencies, networks)
└── .gitignore
```

---

## Step 6: Configure Networks (Important!)

Edit `foundry.toml` to add Sepolia testnet:

```toml
[profile.default]
src = "src"
out = "out"
libs = ["lib"]
solc_version = "0.8.20"

[rpc_endpoints]
localhost = "http://127.0.0.1:8545"
sepolia = "https://eth-sepolia.g.alchemy.com/v2/YOUR_ALCHEMY_KEY"
mainnet = "https://eth-mainnet.g.alchemy.com/v2/YOUR_ALCHEMY_KEY"
```

**What this does:**
- `[rpc_endpoints]` tells forge where to deploy/read from
- RPC = Remote Procedure Call (your connection to Ethereum)
- For now, localhost will work. For Sepolia, you'll need an Alchemy key (free at alchemy.com).

---

## Step 7: Clean Up Sample Code

Delete the sample counter:

```bash
rm src/Counter.sol test/Counter.t.sol script/Counter.s.sol
```

Now you have a blank slate.

---

## Next: You'll Create

1. `src/SplitExpense.sol` — The contract
2. `test/SplitExpense.t.sol` — Tests (in Solidity!)
3. `script/Deploy.s.sol` — Deployment script

---

## Common Forge Commands (You'll Use These)

```bash
# Compile contracts
forge build

# Run all tests
forge test

# Run tests with verbosity (see console.log output)
forge test -v

# Run specific test
forge test --match testDepositWithValidAmount

# Run with fuzz (random inputs)
forge test --fuzz

# Check code coverage
forge coverage

# Deploy to localhost
forge script script/Deploy.s.sol --broadcast --rpc-url localhost

# Deploy to Sepolia
forge script script/Deploy.s.sol --broadcast --rpc-url sepolia --private-key YOUR_PRIVATE_KEY

# Read contract data from chain
cast call <contract-address> "balances(address)" <account-address> --rpc-url sepolia
```

---

## Your Setup Task

Run these commands **in order**:

1. `curl -L https://foundry.paradigm.xyz | bash` (install Foundry)
2. Restart terminal and verify: `forge --version`
3. `cd /Users/eshaanog/Documents/blockchain-lr`
4. `forge init .` (set up project)
5. `forge install openzeppelin/openzeppelin-contracts` (install dependencies)
6. `forge test` (verify it works)
7. Clean up: `rm src/Counter.sol test/Counter.t.sol script/Counter.s.sol`

Once you've done these steps, reply and we'll start writing the `SplitExpense.sol` contract together.

---

## Notes for Deep Understanding

As you run these commands, pay attention to:

- **What files get created** and why
- **What `forge test` output tells you** (compile time, test results)
- **The imports** — how does Foundry know where OpenZeppelin is?

Questions to ask yourself:
- Why is `lib/` a folder?
- What's in `foundry.toml` and why does it matter?
- How does `forge` know how to compile `.sol` files?

These aren't trivial — understanding the build system is part of "knowing blockchain."

Good luck! Let me know once you finish the setup.
