// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/SplitExpense.sol";

/**
 * @title DeployScript
 * @dev Deploy script for SplitExpense contract
 * 
 * This script deploys the SplitExpense contract with 4 hardcoded group members.
 * 
 * Usage:
 *   Local deployment (anvil):
 *     forge script script/Deploy.s.sol --broadcast --rpc-url localhost
 * 
 *   Sepolia testnet:
 *     forge script script/Deploy.s.sol --broadcast --rpc-url sepolia --private-key YOUR_KEY
 * 
 *   Mainnet (production - be careful!):
 *     forge script script/Deploy.s.sol --broadcast --rpc-url mainnet --private-key YOUR_KEY
 */
contract DeployScript is Script {
    
    function run() public {
        // Start broadcasting transactions (these will be executed)
        vm.startBroadcast();
        
        // Use real Foundry test accounts for group members
        // These are the default anvil accounts with actual private keys
        address alice = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;    // Account 0
        address bob = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8;      // Account 1
        address carol = 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC;    // Account 2
        address dave = 0x90F79bf6EB2c4f870365E785982E1f101E93b906;     // Account 3
        
        // Create the contract
        SplitExpense splitExpense = new SplitExpense(alice, bob, carol, dave);
        
        // Log the deployment address
        console.log("SplitExpense deployed to:", address(splitExpense));
        console.log("Group members:");
        console.log("  Alice:", alice);
        console.log("  Bob:", bob);
        console.log("  Carol:", carol);
        console.log("  Dave:", dave);
        
        // Stop broadcasting
        vm.stopBroadcast();
    }
}
