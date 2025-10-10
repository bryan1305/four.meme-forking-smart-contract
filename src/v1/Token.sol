// SPDX-License-Identifier: MIT

pragma solidity 0.8.21;

/**
 * @title Token
 * @notice ERC20 token with bonding curve presale and automated liquidity deployment
 * @dev Implements a fair launch mechanism with virtual AMM pricing before Uniswap listing
 * 
 * Key Features:
 * - Bonding curve presale with constant product formula (k = x * y)
 * - Automatic Uniswap V2 liquidity pool creation at market cap threshold
 * - Deflationary mechanism via burn to address(0)
 * - Immutable references to factory (bag) contract
 * 
 * Security Features:
 * - Reentrancy protection on all payable functions
 * - Custom errors for gas-efficient reverts
 * - Safe ETH transfers using .call{value}()
 * - Input validation on all external functions
 * 
 * @custom:security-contact security@four.meme
 */
contract Token {
    /*//////////////////////////////////////////////////////////////
                             CUSTOM ERRORS
    //////////////////////////////////////////////////////////////*/

    error InvalidAddress();
    error InvalidAmount();
    error PresaleNotOpen();
    error TradingAlreadyOpen();
    error InsufficientBalance();
    error InsufficientETHBalance();
    error TransferFailed();
    error ReentrancyGuard();
    error AllowanceExceeded();

    /*//////////////////////////////////////////////////////////////
                                 EVENTS
    //////////////////////////////////////////////////////////////*/

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event BumpPresale(
        address indexed player, 
        address indexed to, 
        bool indexed buy, 
        uint256 ethAmount, 
        uint256 tokenAmount
    );
    event OpenBumpTrading(address indexed token);

    /*//////////////////////////////////////////////////////////////
                               CONSTANTS
    //////////////////////////////////////////////////////////////*/

    uint8 public constant version = 1;
    uint8 private constant _decimals = 18;
    
    // Bonding curve parameters: k = x * y (constant product formula)
    uint256 private constant K = 20912493692096136 * (10 ** _decimals) * (10 ** _decimals) / 10 ** 7;
    uint256 private constant INITIAL_ETH = 193058 * (10 ** (_decimals - 5));
    uint256 private constant INITIAL_TOKEN = 8322336769759 * (10 ** (_decimals - 5));
    
    // Market cap threshold to trigger liquidity pool creation
    uint256 private constant MCAP_THRESHOLD = 53 * 10 ** (_decimals - 1);
    
    // Fee configuration
    uint256 private constant OPEN_TRADING_FEE = 15 * 10 ** (_decimals - 2);
    uint256 private constant PRESALE_FEE_RATIO = 990; // 99% to user, 1% fee
    uint256 private constant FEE_DENOMINATOR = 1000;
    
    // Uniswap V2 Router address
    IUniswapV2Router02 private constant UNISWAP_V2_ROUTER = 
        IUniswapV2Router02(0x4752ba5DBc23f44D87826276BF6Fd6b1C372aD24);

    /*//////////////////////////////////////////////////////////////
                            STATE VARIABLES
    //////////////////////////////////////////////////////////////*/

    // ERC20 token data
    string public name;
    string public symbol;
    uint256 private _totalSupply;
    
    mapping(address => uint256) private _balances;
    mapping(address => mapping(address => uint256)) private _allowances;

    // Token metadata
    string public introduction;
    string public iconAddress;
    string public twitterAddress;
    string public telegramAddress;
    string public websiteAddress;

    // Trading state
    address private uniswapV2Pair;
    bool public tradingOpen;
    bool public presaleOpen;
    
    // Immutable references
    address public immutable bag;
    address payable public immutable devWallet;
    
    // Reentrancy guard
    uint256 private _locked;

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Initializes the token with metadata and mints total supply to contract
     * @dev Total supply is 1 billion tokens, all minted to this contract for presale
     * 
     * @param _name Token name
     * @param _symbol Token symbol
     * @param _introduction Project description
     * @param _iconAddress URL to token icon
     * @param _twitterAddress Twitter profile URL
     * @param _telegramAddress Telegram group URL
     * @param _websiteAddress Official website URL
     */
    constructor(
        string memory _name,
        string memory _symbol,
        string memory _introduction,
        string memory _iconAddress,
        string memory _twitterAddress,
        string memory _telegramAddress,
        string memory _websiteAddress
    ) {
        name = _name;
        symbol = _symbol;
        introduction = _introduction;
        iconAddress = _iconAddress;
        twitterAddress = _twitterAddress;
        telegramAddress = _telegramAddress;
        websiteAddress = _websiteAddress;

        _totalSupply = 1_000_000_000 * 10 ** _decimals;
        _balances[address(this)] = _totalSupply;
        
        bag = msg.sender;
        devWallet = payable(0xA2CB4a8E7c22045a1B62d2101d7cA8c58e8C4078);
        
        presaleOpen = true;
        _locked = 1;

        emit Transfer(address(0), address(this), _totalSupply);
    }

    /*//////////////////////////////////////////////////////////////
                               MODIFIERS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Prevents reentrancy attacks
     */
    modifier nonReentrant() {
        if (_locked != 1) revert ReentrancyGuard();
        _locked = 2;
        _;
        _locked = 1;
    }

    /*//////////////////////////////////////////////////////////////
                            ERC20 FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Returns the number of decimals used by the token
     */
    function decimals() public pure returns (uint8) {
        return _decimals;
    }

    /**
     * @notice Returns the total token supply
     * @dev Decreases when tokens are burned to address(0)
     */
    function totalSupply() public view returns (uint256) {
        return _totalSupply;
    }

    /**
     * @notice Returns the token balance of an account
     */
    function balanceOf(address account) public view returns (uint256) {
        return _balances[account];
    }

    /**
     * @notice Transfers tokens to a recipient
     */
    function transfer(address recipient, uint256 amount) public returns (bool) {
        _transfer(msg.sender, recipient, amount);
        return true;
    }

    /**
     * @notice Returns the remaining number of tokens that spender can spend on behalf of owner
     */
    function allowance(address owner, address spender) public view returns (uint256) {
        return _allowances[owner][spender];
    }

    /**
     * @notice Sets amount as the allowance of spender over the caller's tokens
     */
    function approve(address spender, uint256 amount) public returns (bool) {
        _approve(msg.sender, spender, amount);
        return true;
    }

    /**
     * @notice Transfers tokens from sender to recipient using the allowance mechanism
     */
    function transferFrom(address sender, address recipient, uint256 amount) public returns (bool) {
        uint256 currentAllowance = _allowances[sender][msg.sender];
        if (currentAllowance < amount) revert AllowanceExceeded();
        
        _transfer(sender, recipient, amount);
        
        unchecked {
            _approve(sender, msg.sender, currentAllowance - amount);
        }
        
        return true;
    }

    /*//////////////////////////////////////////////////////////////
                         INTERNAL ERC20 LOGIC
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Internal transfer function with validation
     * @dev Implements burn mechanism when transferring to address(0)
     */
    function _transfer(address from, address to, uint256 amount) private {
        if (from == address(0)) revert InvalidAddress();
        if (amount == 0) revert InvalidAmount();
        if (_balances[from] < amount) revert InsufficientBalance();

        unchecked {
            _balances[from] -= amount;
            _balances[to] += amount;
        }
        
        emit Transfer(from, to, amount);

        // Deflationary burn mechanism
        if (to == address(0)) {
            unchecked {
                _totalSupply -= amount;
            }
        }
    }

    /**
     * @notice Internal approval function
     */
    function _approve(address owner, address spender, uint256 amount) private {
        if (owner == address(0)) revert InvalidAddress();
        if (spender == address(0)) revert InvalidAddress();
        
        _allowances[owner][spender] = amount;
        emit Approval(owner, spender, amount);
    }

    /*//////////////////////////////////////////////////////////////
                          PRESALE FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Calculates token output for current ETH input using bonding curve
     * @dev Uses constant product formula: k = (ethReserve) * (tokenReserve)
     * @return tokenAmount The amount of tokens to be received
     */
    function _presaleTokenCalculation() private view returns (uint256 tokenAmount) {
        uint256 ethReserve = address(this).balance + INITIAL_ETH;
        uint256 tokenReserve = _balances[address(this)] + INITIAL_TOKEN;
        
        tokenAmount = tokenReserve - (K / ethReserve);
        return tokenAmount;
    }

    /**
     * @notice Calculates ETH output for token input using bonding curve
     * @param tokenAmount The amount of tokens to sell
     * @return ethAmount The amount of ETH to be received
     */
    function _presaleETHCalculation(uint256 tokenAmount) private view returns (uint256 ethAmount) {
        uint256 ethReserve = address(this).balance + INITIAL_ETH;
        uint256 tokenReserve = _balances[address(this)] + INITIAL_TOKEN;
        
        ethAmount = ethReserve - (K / (tokenReserve + tokenAmount));
        return ethAmount;
    }

    /**
     * @notice Swaps ETH for tokens during presale
     * @dev Implements bonding curve pricing with 1% fee
     * @param to Address to receive tokens
     * 
     * Requirements:
     * - Presale must be open
     * - msg.value must be greater than 0
     * - Contract must have sufficient token balance
     * 
     * Effects:
     * - Transfers tokens to buyer
     * - Sends fee to dev wallet
     * - May trigger liquidity pool creation if threshold reached
     */
    function presaleSwapETHForToken(address to) public payable nonReentrant {
        if (!presaleOpen) revert PresaleNotOpen();
        if (msg.value == 0) revert InvalidAmount();
        if (to == address(0)) revert InvalidAddress();

        // Calculate fee and net ETH amount
        uint256 ethAmount = (msg.value * PRESALE_FEE_RATIO) / FEE_DENOMINATOR;
        uint256 swapFee = msg.value - ethAmount;
        
        // Transfer fee to dev wallet
        _safeTransferETH(devWallet, swapFee);

        // Calculate tokens to receive based on bonding curve
        uint256 tokenAmount = _presaleTokenCalculation();
        if (tokenAmount > _balances[address(this)]) revert InsufficientBalance();

        // Transfer tokens to buyer
        _transfer(address(this), to, tokenAmount);

        emit BumpPresale(msg.sender, to, true, msg.value, tokenAmount);

        // Check if market cap threshold reached to open trading
        if (address(this).balance > MCAP_THRESHOLD) {
            _safeTransferETH(devWallet, OPEN_TRADING_FEE);
            _openTrading();
        }
    }

    /**
     * @notice Swaps tokens for ETH during presale
     * @dev Implements bonding curve pricing with 1% fee
     * @param to Address to receive ETH
     * @param tokenAmount Amount of tokens to sell
     * 
     * Requirements:
     * - Presale must be open
     * - tokenAmount must be greater than 0
     * - Contract must have sufficient ETH balance
     */
    function presaleSwapTokenForETH(address to, uint256 tokenAmount) external nonReentrant {
        if (!presaleOpen) revert PresaleNotOpen();
        if (tokenAmount == 0) revert InvalidAmount();
        if (to == address(0)) revert InvalidAddress();

        // Calculate ETH to receive
        uint256 ethAmount = _presaleETHCalculation(tokenAmount);
        if (address(this).balance < ethAmount) revert InsufficientETHBalance();
        
        // Calculate fee and net ETH
        uint256 ethForPlayer = (ethAmount * PRESALE_FEE_RATIO) / FEE_DENOMINATOR;
        uint256 swapFee = ethAmount - ethForPlayer;
        
        // Transfer fee to dev wallet
        _safeTransferETH(devWallet, swapFee);

        // Transfer tokens from seller to contract
        _transfer(msg.sender, address(this), tokenAmount);

        // Transfer ETH to seller
        _safeTransferETH(payable(to), ethForPlayer);

        emit BumpPresale(msg.sender, to, false, ethForPlayer, tokenAmount);
    }

    /**
     * @notice Fallback function to allow direct ETH transfers for presale
     */
    receive() external payable {
        presaleSwapETHForToken(msg.sender);
    }

    /*//////////////////////////////////////////////////////////////
                      PRESALE VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Calculates token output for a given ETH input
     * @param ethTotal Total ETH amount to spend (including fees)
     * @return tokenAmount Expected token output
     */
    function calPresaleSwapETHForToken(uint256 ethTotal) external view returns (uint256 tokenAmount) {
        uint256 ethAmount = (ethTotal * PRESALE_FEE_RATIO) / FEE_DENOMINATOR;
        uint256 ethReserve = ethAmount + address(this).balance + INITIAL_ETH;
        uint256 tokenReserve = _balances[address(this)] + INITIAL_TOKEN;
        
        tokenAmount = tokenReserve - (K / ethReserve);
        
        if (tokenAmount > _balances[address(this)]) revert InsufficientBalance();
        return tokenAmount;
    }

    /**
     * @notice Calculates ETH output for a given token input
     * @param tokenAmount Token amount to sell
     * @return ethForPlayer Expected ETH output (after fees)
     */
    function calPresaleSwapTokenForETH(uint256 tokenAmount) external view returns (uint256 ethForPlayer) {
        uint256 ethAmount = _presaleETHCalculation(tokenAmount);
        ethForPlayer = (ethAmount * PRESALE_FEE_RATIO) / FEE_DENOMINATOR;
        
        if (ethAmount > address(this).balance) revert InsufficientETHBalance();
        return ethForPlayer;
    }

    /**
     * @notice Calculates required ETH for exact token output
     * @param tokenAmount Exact token amount desired
     * @return ethTotal Required ETH input (including fees)
     */
    function calPresaleSwapETHForExactToken(uint256 tokenAmount) external view returns (uint256 ethTotal) {
        if (tokenAmount > _balances[address(this)]) revert InsufficientBalance();
        
        uint256 tokenReserve = _balances[address(this)] + INITIAL_TOKEN;
        uint256 currentETH = address(this).balance + INITIAL_ETH;
        
        uint256 ethAmount = (K / (tokenReserve - tokenAmount)) - currentETH;
        ethTotal = (ethAmount * FEE_DENOMINATOR) / PRESALE_FEE_RATIO;
        
        return ethTotal;
    }

    /**
     * @notice Calculates required token input for exact ETH output
     * @param ethAmount Exact ETH amount desired (after fees)
     * @return tokenAmount Required token input
     */
    function calPresaleSwapTokenForExactETH(uint256 ethAmount) external view returns (uint256 tokenAmount) {
        uint256 ethTotal = (ethAmount * FEE_DENOMINATOR) / PRESALE_FEE_RATIO;
        if (ethTotal > address(this).balance) revert InsufficientETHBalance();
        
        uint256 ethReserve = address(this).balance + INITIAL_ETH;
        uint256 tokenReserve = _balances[address(this)] + INITIAL_TOKEN;
        
        tokenAmount = (K / (ethReserve - ethTotal)) - tokenReserve;
        
        return tokenAmount;
    }

    /*//////////////////////////////////////////////////////////////
                         TRADING FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Opens trading by creating Uniswap V2 pair and adding liquidity
     * @dev Called automatically when market cap threshold is reached
     * 
     * Effects:
     * - Creates Uniswap V2 pair
     * - Adds all contract tokens and ETH as liquidity
     * - Sets tradingOpen to true and presaleOpen to false
     * - Burns LP tokens by sending to address(0)
     */
    function _openTrading() private {
        if (tradingOpen) revert TradingAlreadyOpen();

        // Approve router to spend tokens
        _approve(address(this), address(UNISWAP_V2_ROUTER), _totalSupply);

        // Create Uniswap V2 pair
        uniswapV2Pair = IUniswapV2Factory(UNISWAP_V2_ROUTER.factory())
            .createPair(address(this), UNISWAP_V2_ROUTER.WETH());

        // Add liquidity (LP tokens sent to address(0) for permanent lock)
        UNISWAP_V2_ROUTER.addLiquidityETH{value: address(this).balance}(
            address(this),
            _balances[address(this)],
            0,
            0,
            address(0), // Burn LP tokens
            block.timestamp
        );

        // Approve Uniswap to spend LP tokens (for potential future operations)
        IERC20(uniswapV2Pair).approve(address(UNISWAP_V2_ROUTER), type(uint256).max);

        tradingOpen = true;
        presaleOpen = false;

        emit OpenBumpTrading(address(this));
    }

    /**
     * @notice Returns the current market capitalization
     * @dev Calculates based on presale bonding curve or Uniswap pool reserves
     * @return Market cap in ETH terms (scaled by 10^18)
     */
    function mCap() external view returns (uint256) {
        if (!tradingOpen) {
            // Presale phase: use bonding curve pricing
            uint256 ethReserve = address(this).balance + INITIAL_ETH;
            uint256 tokenReserve = _balances[address(this)] + INITIAL_TOKEN;
            uint256 price = (ethReserve * 10 ** 18) / tokenReserve;
            return (_totalSupply * price) / 10 ** 18;
        } else {
            // Trading phase: use Uniswap pool pricing
            (uint112 r1, uint112 r2,) = IUniswapV2Pair(uniswapV2Pair).getReserves();
            
            // Determine which reserve is ETH and which is token
            (uint256 ethReserve, uint256 tokenReserve) = address(this) > UNISWAP_V2_ROUTER.WETH() 
                ? (uint256(r1), uint256(r2)) 
                : (uint256(r2), uint256(r1));
            
            uint256 price = (ethReserve * 10 ** 18) / tokenReserve;
            return (_totalSupply * price) / 10 ** 18;
        }
    }

    /*//////////////////////////////////////////////////////////////
                          HELPER FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Safe ETH transfer using .call{value}()
     * @dev Reverts on failure with TransferFailed error
     */
    function _safeTransferETH(address payable to, uint256 amount) private {
        (bool success, ) = to.call{value: amount}("");
        if (!success) revert TransferFailed();
    }
}

/*//////////////////////////////////////////////////////////////
                        INTERFACE DEFINITIONS
//////////////////////////////////////////////////////////////*/

interface IERC20 {
    function approve(address spender, uint256 amount) external returns (bool);
}

interface IUniswapV2Pair {
    function getReserves() external view returns (uint112 reserve0, uint112 reserve1, uint32 blockTimestampLast);
}

interface IUniswapV2Factory {
    function createPair(address tokenA, address tokenB) external returns (address pair);
}

interface IUniswapV2Router02 {
    function factory() external pure returns (address);
    function WETH() external pure returns (address);
    function addLiquidityETH(
        address token,
        uint256 amountTokenDesired,
        uint256 amountTokenMin,
        uint256 amountETHMin,
        address to,
        uint256 deadline
    ) external payable returns (uint256 amountToken, uint256 amountETH, uint256 liquidity);
}