// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title AnchorRegistry
/// @notice Append-only registry of commitments to MedChain block hashes.
/// @dev Registry pattern: the contract stores only integrity commitments and
/// holds no funds, so it needs no owner, pause, or upgrade mechanism.
contract AnchorRegistry {
    // keccak256(abi.encode(chainHash, blockHash)) -> Ethereum block number.
    // A nonzero value means the commitment was recorded.
    mapping(bytes32 => uint256) public anchorBlock;

    /// @notice Emitted once per accepted commitment.
    event Anchored(
        bytes32 indexed chainHash,
        bytes32 indexed blockHash,
        address indexed sender,
        uint256 ethBlock
    );

    /// @notice Record a commitment. Reverts on duplicates to keep one canonical
    /// anchor per (chain hash, block hash) pair.
    function anchor(bytes32 chainHash, bytes32 blockHash) external {
        bytes32 key = keccak256(abi.encode(chainHash, blockHash));
        // Prevent overwriting an existing commitment with a different sender.
        require(anchorBlock[key] == 0, "already anchored");
        anchorBlock[key] = block.number;
        emit Anchored(chainHash, blockHash, msg.sender, block.number);
    }

    /// @notice Check whether a commitment was recorded.
    function isAnchored(bytes32 chainHash, bytes32 blockHash) external view returns (bool) {
        return anchorBlock[keccak256(abi.encode(chainHash, blockHash))] != 0;
    }
}
