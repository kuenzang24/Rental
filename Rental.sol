// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

contract RentalEscrow {
    address public tenant;
    address public landlord;
    address public inspector; // The "Oracle" address
    uint256 public depositAmount;

    enum State { AWAITING_DEPOSIT, LOCKED, RELEASED, DISPUTED }
    State public currentState;

    event DepositReceived(address indexed tenant, uint256 amount);
    event InspectionCompleted(bool success);
    event FundsReleased(address indexed to, uint256 amount);
    event DisputeFlagged(uint256 amount);

    modifier onlyInspector() {
        require(msg.sender == inspector, "Only the designated inspector can call this.");
        _;
    }

    modifier inState(State _state) {
        require(currentState == _state, "Invalid contract state for this action.");
        _;
    }

    constructor(address _landlord, address _inspector) {
        landlord = _landlord;
        inspector = _inspector;
        currentState = State.AWAITING_DEPOSIT;
    }

    // Tenant deposits the funds to lock the contract
    function deposit() external payable inState(State.AWAITING_DEPOSIT) {
        require(msg.value > 0, "Deposit must be greater than 0");
        tenant = msg.sender;
        depositAmount = msg.value;
        currentState = State.LOCKED;
        emit DepositReceived(tenant, msg.value);
    }

    // The Oracle/Inspector calls this after the move-out inspection
    function finalizeInspection(bool isSuccessful) external onlyInspector inState(State.LOCKED) {
        emit InspectionCompleted(isSuccessful);

        if (isSuccessful) {
            // Path A: No damage - Auto-release to Landlord (per slide instructions)
            currentState = State.RELEASED;
            (bool sent, ) = landlord.call{value: address(this).balance}("");
            require(sent, "Failed to send Ether");
            emit FundsReleased(landlord, depositAmount);
        } else {
            // Path B: Damage detected - Flag for Manual Review
            currentState = State.DISPUTED;
            emit DisputeFlagged(depositAmount);
        }
    }

    // Manual resolution for disputed cases (could be expanded to a Multi-Sig)
    function resolveDispute(address payable _payTo) external onlyInspector inState(State.DISPUTED) {
        currentState = State.RELEASED;
        (bool sent, ) = _payTo.call{value: address(this).balance}("");
        require(sent, "Failed to resolve dispute");
        emit FundsReleased(_payTo, address(this).balance);
    }
}