#!/bin/bash

# Helper script to test the SplitExpense contract
# Usage: ./test-contract.sh <command> [args...]

CONTRACT="0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512"
RPC="--rpc-url localhost"

ALICE="0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266"
BOB="0x70997970C51812dc3A010C7d01b50e0d17dc79C8"
CAROL="0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC"
DAVE="0x90F79bf6EB2c4f870365E785982E1f101E93b906"

ALICE_KEY="0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"
BOB_KEY="0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d"
CAROL_KEY="0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a"
DAVE_KEY="0x7c852118294e51e653712a81e05800f419141751be58f605c371e15141b007a6"

# Convert wei to ETH
wei_to_eth() {
    echo "scale=18; $1 / 1000000000000000000" | bc
}

# Convert decimal to hex
dec_to_hex() {
    printf "0x%x\n" $1
}

case "$1" in
    members)
        echo "=== Group Members ==="
        echo "Alice: $ALICE"
        echo "Bob:   $BOB"
        echo "Carol: $CAROL"
        echo "Dave:  $DAVE"
        ;;
    
    create-expense)
        AMOUNT="${2:-1000000000000000000}"  # Default 1 ETH
        DESC="${3:-Test Expense}"
        MEMBER_ARRAY="[$ALICE,$BOB,$CAROL,$DAVE]"
        
        echo "Creating expense: $DESC, Amount: $(wei_to_eth $AMOUNT) ETH"
        cast send $CONTRACT \
            "createExpense(uint256,string,address[])" \
            "$AMOUNT" \
            "$DESC" \
            "$MEMBER_ARRAY" \
            --value $AMOUNT \
            --private-key $ALICE_KEY \
            $RPC
        ;;
    
    pay-share)
        EXPENSE_ID="${2:-0}"
        MEMBER="${3:-bob}"
        AMOUNT="${4:-250000000000000000}"  # Default 0.25 ETH
        
        case $MEMBER in
            bob)
                KEY=$BOB_KEY
                ADDR=$BOB
                ;;
            carol)
                KEY=$CAROL_KEY
                ADDR=$CAROL
                ;;
            dave)
                KEY=$DAVE_KEY
                ADDR=$DAVE
                ;;
            *)
                echo "Unknown member: $MEMBER"
                exit 1
                ;;
        esac
        
        echo "=== $MEMBER paying share ==="
        echo "Expense ID: $EXPENSE_ID"
        echo "Amount: $(wei_to_eth $AMOUNT) ETH"
        
        cast send $CONTRACT \
            "payShare(uint256)" \
            "$EXPENSE_ID" \
            --value $AMOUNT \
            --private-key $KEY \
            $RPC
        ;;
    
    settle)
        EXPENSE_ID="${2:-0}"
        echo "Settling expense #$EXPENSE_ID..."
        cast send $CONTRACT \
            "settleExpense(uint256)" \
            "$EXPENSE_ID" \
            --private-key $ALICE_KEY \
            $RPC
        ;;
    
    get-balance)
        MEMBER="${2:-alice}"
        
        case $MEMBER in
            alice) ADDR=$ALICE ;;
            bob) ADDR=$BOB ;;
            carol) ADDR=$CAROL ;;
            dave) ADDR=$DAVE ;;
            *) echo "Unknown member"; exit 1 ;;
        esac
        
        HEX=$(cast call $CONTRACT "getBalance(address)" "$ADDR" $RPC)
        DEC=$(cast --to-dec $HEX)
        ETH=$(echo "scale=18; $DEC / 1000000000000000000" | bc)
        
        echo "$MEMBER balance: $ETH ETH"
        ;;
    
    get-paid)
        EXPENSE_ID="${2:-0}"
        MEMBER="${3:-alice}"
        
        case $MEMBER in
            alice) ADDR=$ALICE ;;
            bob) ADDR=$BOB ;;
            carol) ADDR=$CAROL ;;
            dave) ADDR=$DAVE ;;
            *) echo "Unknown member"; exit 1 ;;
        esac
        
        HEX=$(cast call $CONTRACT "getPaid(uint256,address)" "$EXPENSE_ID" "$ADDR" $RPC)
        DEC=$(cast --to-dec $HEX)
        ETH=$(echo "scale=18; $DEC / 1000000000000000000" | bc)
        
        echo "$MEMBER paid for expense #$EXPENSE_ID: $ETH ETH"
        ;;
    
    get-expense)
        EXPENSE_ID="${2:-0}"
        echo "=== Expense #$EXPENSE_ID ==="
        cast call $CONTRACT "getExpense(uint256)" "$EXPENSE_ID" $RPC
        ;;
    
    all-paid)
        EXPENSE_ID="${2:-0}"
        RESULT=$(cast call $CONTRACT "allMembersPaid(uint256)" "$EXPENSE_ID" $RPC)
        if [ "$RESULT" = "0x0000000000000000000000000000000000000000000000000000000000000001" ]; then
            echo "Expense #$EXPENSE_ID: ✅ All members paid"
        else
            echo "Expense #$EXPENSE_ID: ❌ Not all members paid"
        fi
        ;;
    
    withdraw)
        MEMBER="${2:-alice}"
        
        case $MEMBER in
            alice) KEY=$ALICE_KEY ;;
            bob) KEY=$BOB_KEY ;;
            carol) KEY=$CAROL_KEY ;;
            dave) KEY=$DAVE_KEY ;;
            *) echo "Unknown member"; exit 1 ;;
        esac
        
        echo "=== $MEMBER withdrawing ==="
        cast send $CONTRACT \
            "withdraw()" \
            --private-key $KEY \
            $RPC
        ;;
    
    *)
        echo "Usage: $0 <command> [args]"
        echo ""
        echo "Commands:"
        echo "  members                        - Show group members"
        echo "  create-expense [amount] [desc] - Create expense"
        echo "  pay-share <id> <member> [amt]  - Pay share (alice, bob, carol, dave)"
        echo "  settle <id>                    - Settle expense"
        echo "  get-balance <member>           - Show member balance to withdraw"
        echo "  get-paid <id> <member>         - Show what member paid"
        echo "  get-expense <id>               - Show expense details"
        echo "  all-paid <id>                  - Check if all paid"
        echo "  withdraw <member>              - Withdraw balance"
        echo ""
        echo "Example flow:"
        echo "  $0 create-expense"
        echo "  $0 pay-share 0 bob"
        echo "  $0 pay-share 0 carol"
        echo "  $0 pay-share 0 dave"
        echo "  $0 all-paid 0"
        echo "  $0 settle 0"
        echo "  $0 get-balance alice"
        echo "  $0 withdraw alice"
        ;;
esac
