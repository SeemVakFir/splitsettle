// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Minimal ERC-20 interface (tUSD8 on Aevum testnet is a standard ERC-20, 6 decimals).
interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

/// @title SplitSettle — group split-payment escrow for tUSD8 on Aevum testnet (chain 44005)
/// @notice One creator opens a "split" naming a payee and a total amount. Participants
///         contribute their shares in tUSD8 into escrow. When the split is fully funded
///         before its deadline, anyone can release the full amount to the payee.
///         If the deadline passes underfunded, every contributor can withdraw a full refund.
/// @dev    Design goals, mapped to the Aevum Builder Challenge #1 judging criteria:
///         - Safety/trust: funds only move to the named payee on full funding, or back to
///           contributors after expiry. No admin key, no fee skim, no upgrade path.
///         - Confirmation of Payee: an on-chain name registry lets payers verify the
///           human-readable name registered for the payee address before contributing
///           (QDay's ERC-8004 registry is not open for this challenge, so the mapping
///           lives in this contract, exactly as the starter-kit docs suggest).
///         - Exact-amount safety: contributions are capped at the remaining amount, so a
///           split can never be over-funded (the starter kit warns that "any amount"
///           payments are a footgun; SplitSettle keys every payment to a specific split).
contract SplitSettle {
    IERC20 public immutable token;

    enum Status {
        Open,
        Released,
        Expired
    }

    struct Split {
        address creator;
        address payee;
        uint256 totalAmount; // in tUSD8 base units (6 decimals)
        uint256 funded; // total contributed so far
        uint64 deadline; // unix timestamp
        Status status;
    }

    uint256 public nextSplitId = 1;
    mapping(uint256 => Split) public splits;
    mapping(uint256 => mapping(address => uint256)) public contributions;

    /// @notice Confirmation-of-Payee registry: address -> self-registered display name.
    mapping(address => string) public payeeNames;

    event SplitCreated(
        uint256 indexed splitId, address indexed creator, address indexed payee, uint256 totalAmount, uint64 deadline
    );
    event Contributed(uint256 indexed splitId, address indexed contributor, uint256 amount, uint256 fundedTotal);
    event Released(uint256 indexed splitId, address indexed payee, uint256 amount);
    event Refunded(uint256 indexed splitId, address indexed contributor, uint256 amount);
    event PayeeNameRegistered(address indexed account, string name);

    error ZeroAddress();
    error ZeroAmount();
    error DeadlineInPast();
    error SplitNotFound();
    error SplitNotOpen();
    error ExceedsRemaining(uint256 remaining);
    error NotFullyFunded();
    error NotExpired();
    error DeadlinePassed();
    error NothingToRefund();
    error TransferFailed();

    constructor(address token_) {
        if (token_ == address(0)) revert ZeroAddress();
        token = IERC20(token_);
    }

    /// @notice Register (or update) the display name shown for your address before you get paid.
    function registerPayeeName(string calldata name) external {
        payeeNames[msg.sender] = name;
        emit PayeeNameRegistered(msg.sender, name);
    }

    /// @notice Open a new split. The payee can be any address; payers should check
    ///         `payeeNames[payee]` before contributing (Confirmation of Payee).
    function createSplit(address payee, uint256 totalAmount, uint64 deadline) external returns (uint256 splitId) {
        if (payee == address(0)) revert ZeroAddress();
        if (totalAmount == 0) revert ZeroAmount();
        if (deadline <= block.timestamp) revert DeadlineInPast();

        splitId = nextSplitId++;
        splits[splitId] = Split({
            creator: msg.sender,
            payee: payee,
            totalAmount: totalAmount,
            funded: 0,
            deadline: deadline,
            status: Status.Open
        });
        emit SplitCreated(splitId, msg.sender, payee, totalAmount, deadline);
    }

    /// @notice Contribute tUSD8 toward an open split. Caller must have approved this
    ///         contract for at least `amount`. Contributions are capped at the amount
    ///         still needed, so a split can never overshoot its target.
    function contribute(uint256 splitId, uint256 amount) external {
        Split storage s = _openSplit(splitId);
        if (amount == 0) revert ZeroAmount();
        uint256 remaining = s.totalAmount - s.funded;
        if (amount > remaining) revert ExceedsRemaining(remaining);

        s.funded += amount;
        contributions[splitId][msg.sender] += amount;
        if (!token.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
        emit Contributed(splitId, msg.sender, amount, s.funded);
    }

    /// @notice Release the escrowed total to the payee once the split is fully funded.
    ///         Callable by anyone (creator, payee, or any contributor), before or after
    ///         the deadline — a fully funded split always settles to the payee.
    function release(uint256 splitId) external {
        Split storage s = splits[splitId];
        if (s.creator == address(0)) revert SplitNotFound();
        if (s.status != Status.Open) revert SplitNotOpen();
        if (s.funded < s.totalAmount) revert NotFullyFunded();

        s.status = Status.Released;
        if (!token.transfer(s.payee, s.totalAmount)) revert TransferFailed();
        emit Released(splitId, s.payee, s.totalAmount);
    }

    /// @notice After the deadline, each contributor of an underfunded split can withdraw
    ///         their full contribution. The first call flips the split to Expired; later
    ///         contributors can still refund from the Expired state. Fully funded splits
    ///         must use release() instead, even after the deadline.
    function refund(uint256 splitId) external {
        Split storage s = splits[splitId];
        if (s.creator == address(0)) revert SplitNotFound();
        if (s.status == Status.Released) revert SplitNotOpen();
        if (block.timestamp < s.deadline) revert NotExpired();
        if (s.funded >= s.totalAmount) revert NotFullyFunded(); // fully funded: use release()

        s.status = Status.Expired;
        uint256 amount = contributions[splitId][msg.sender];
        if (amount == 0) revert NothingToRefund();
        contributions[splitId][msg.sender] = 0;
        s.funded -= amount;
        if (!token.transfer(msg.sender, amount)) revert TransferFailed();
        emit Refunded(splitId, msg.sender, amount);
    }

    /// @notice Convenience view: amount still needed to fully fund a split.
    function remainingOf(uint256 splitId) external view returns (uint256) {
        Split storage s = splits[splitId];
        if (s.creator == address(0)) revert SplitNotFound();
        return s.totalAmount - s.funded;
    }

    function _openSplit(uint256 splitId) internal view returns (Split storage s) {
        s = splits[splitId];
        if (s.creator == address(0)) revert SplitNotFound();
        if (s.status != Status.Open) revert SplitNotOpen();
        if (block.timestamp >= s.deadline) revert DeadlinePassed();
    }
}
