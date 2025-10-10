// SPDX-License-Identifier: MIT

pragma solidity 0.8.21;

import {Token} from "./Token.sol";

/**
 * @title Bag
 * @notice Factory contract for creating and managing token deployments
 * @dev Implements the factory pattern for token creation with optional presale participation
 * 
 * Security Features:
 * - Reentrancy protection on payable functions
 * - Input validation on all external calls
 * - Custom errors for gas-efficient reverts
 * 
 * @custom:security-contact security@four.meme
 */
contract Bag {
    /*//////////////////////////////////////////////////////////////
                             CUSTOM ERRORS
    //////////////////////////////////////////////////////////////*/

    /// @notice Thrown when an invalid parameter is provided (empty string or zero address)
    error InvalidParameter(string param);
    
    /// @notice Thrown when ETH value is required but not provided
    error InsufficientETH();
    
    /// @notice Thrown when a function is called recursively (reentrancy attempt)
    error ReentrancyGuard();

    /*//////////////////////////////////////////////////////////////
                                 EVENTS
    //////////////////////////////////////////////////////////////*/

    /// @notice Emitted when a new token is created
    /// @param deployer The address that initiated the token creation
    /// @param token The address of the newly created token
    /// @param name The name of the token
    /// @param symbol The symbol of the token
    event TokenCreated(
        address indexed deployer, 
        address indexed token, 
        string name, 
        string symbol
    );

    /// @notice Emitted when a token is created with immediate presale purchase
    /// @param deployer The address that initiated the creation and purchase
    /// @param token The address of the newly created token
    /// @param ethAmount The amount of ETH used for the initial purchase
    event TokenCreatedAndPurchased(
        address indexed deployer, 
        address indexed token, 
        uint256 ethAmount
    );

    /*//////////////////////////////////////////////////////////////
                            STATE VARIABLES
    //////////////////////////////////////////////////////////////*/

    /// @notice Maps token addresses to their creators
    /// @dev Used to track token ownership and provenance
    mapping(address => address) public maker;

    /// @notice Total number of tokens created through this factory
    /// @dev Incremented atomically with each token creation
    uint256 public totalMaker;

    /// @dev Reentrancy guard state
    uint256 private _locked;

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Initializes the Bag factory contract
     * @dev Sets initial state with zero tokens created
     */
    constructor() {
        _locked = 1;
    }

    /*//////////////////////////////////////////////////////////////
                               MODIFIERS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Prevents reentrancy attacks on protected functions
     * @dev Uses a simple lock pattern for gas efficiency
     */
    modifier nonReentrant() {
        if (_locked != 1) revert ReentrancyGuard();
        _locked = 2;
        _;
        _locked = 1;
    }

    /**
     * @notice Validates that a string parameter is not empty
     * @param value The string to validate
     * @param paramName The parameter name for error reporting
     */
    modifier validString(string memory value, string memory paramName) {
        if (bytes(value).length == 0) revert InvalidParameter(paramName);
        _;
    }

    /*//////////////////////////////////////////////////////////////
                           EXTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Creates a new token with specified parameters
     * @dev Deploys a new Token contract and registers it in the factory
     * 
     * @param _name The full name of the token (e.g., "My Token")
     * @param _symbol The trading symbol of the token (e.g., "MTK")
     * @param _introduction A brief description of the token project
     * @param _iconAddress IPFS or HTTP URL to the token icon/logo
     * @param _twitterAddress Twitter profile URL for the project
     * @param _telegramAddress Telegram group/channel URL
     * @param _websiteAddress Official website URL
     * 
     * @return tokenAddress The address of the newly deployed token contract
     * 
     * Requirements:
     * - Name and symbol must not be empty
     * - All social links should be valid (validated off-chain)
     * 
     * Emits a {TokenCreated} event
     */
    function createBump(
        string memory _name,
        string memory _symbol,
        string memory _introduction,
        string memory _iconAddress,
        string memory _twitterAddress,
        string memory _telegramAddress,
        string memory _websiteAddress
    ) 
        public 
        validString(_name, "name")
        validString(_symbol, "symbol")
        returns (address tokenAddress) 
    {
        // Deploy new token contract
        Token token = new Token(
            _name, 
            _symbol, 
            _introduction, 
            _iconAddress, 
            _twitterAddress, 
            _telegramAddress, 
            _websiteAddress
        );

        tokenAddress = address(token);

        // Register token creator
        maker[tokenAddress] = msg.sender;
        
        // Increment total token count with unchecked block for gas optimization
        // Safe: uint256 overflow is practically impossible
        unchecked {
            ++totalMaker;
        }

        emit TokenCreated(msg.sender, tokenAddress, _name, _symbol);

        return tokenAddress;
    }

    /**
     * @notice Creates a new token and immediately participates in its presale
     * @dev Combines token creation with presale purchase in a single atomic transaction
     * 
     * @param _name The full name of the token
     * @param _symbol The trading symbol of the token
     * @param _introduction A brief description of the token project
     * @param _iconAddress IPFS or HTTP URL to the token icon/logo
     * @param _twitterAddress Twitter profile URL for the project
     * @param _telegramAddress Telegram group/channel URL
     * @param _websiteAddress Official website URL
     * 
     * @return tokenAddress The address of the newly deployed token contract
     * 
     * Requirements:
     * - msg.value must be greater than 0
     * - Name and symbol must not be empty
     * - Token presale must be open (checked in Token contract)
     * 
     * Effects:
     * - Creates a new token
     * - Transfers msg.value to the token's presale
     * - Caller receives presale tokens based on bonding curve
     * 
     * Emits:
     * - {TokenCreated} event
     * - {TokenCreatedAndPurchased} event
     * - {BumpPresale} event (from Token contract)
     */
    function createBumpAndBuy(
        string memory _name,
        string memory _symbol,
        string memory _introduction,
        string memory _iconAddress,
        string memory _twitterAddress,
        string memory _telegramAddress,
        string memory _websiteAddress
    ) 
        external 
        payable 
        nonReentrant
        returns (address tokenAddress) 
    {
        // Validate ETH sent
        if (msg.value == 0) revert InsufficientETH();

        // Create the token
        tokenAddress = createBump(
            _name, 
            _symbol, 
            _introduction, 
            _iconAddress, 
            _twitterAddress, 
            _telegramAddress, 
            _websiteAddress
        );

        // Participate in presale
        // Note: Token contract handles the presale logic and validations
        Token(payable(tokenAddress)).presaleSwapETHForToken{value: msg.value}(msg.sender);

        emit TokenCreatedAndPurchased(msg.sender, tokenAddress, msg.value);

        return tokenAddress;
    }

    /*//////////////////////////////////////////////////////////////
                            VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Returns the creator address for a given token
     * @param tokenAddress The address of the token to query
     * @return creator The address that created the token, or address(0) if not found
     */
    function getTokenCreator(address tokenAddress) external view returns (address creator) {
        return maker[tokenAddress];
    }

    /**
     * @notice Returns the total number of tokens created by this factory
     * @return total The total count of tokens created
     */
    function getTotalTokensCreated() external view returns (uint256 total) {
        return totalMaker;
    }
}
