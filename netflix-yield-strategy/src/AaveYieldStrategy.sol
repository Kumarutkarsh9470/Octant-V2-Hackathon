// SPDX-License-Identifier: AGPL-3.0
pragma solidity ^0.8.20;

import {IERC20} from "./interfaces/IERC20.sol";
import {IERC4626} from "./interfaces/IERC4626.sol";
import {IPool} from "./interfaces/IPool.sol";
import {IAToken} from "./interfaces/IAToken.sol";

/**
 * @title AaveYieldStrategy
 * @author Netflix Yield Strategy Team
 * @notice ERC-4626 vault implementing Octant v2 Yield Donating Strategy pattern with Aave V3 integration
 * @dev This contract deposits USDC into Aave V3, tracks profit/loss, and mints donation shares to a processor
 *      The donation shares represent yield that can be redeemed for subscription payments
 *      Implements full ERC-4626 standard for maximum composability
 *      Gas optimized with immutable variables and efficient storage packing
 */
contract AaveYieldStrategy is IERC4626 {
    // ============================================
    // STATE VARIABLES
    // ============================================
    
    /// @notice The underlying asset (USDC) that users deposit
    IERC20 public immutable underlyingAsset;
    
    /// @notice Aave V3 aToken (aUSDC) representing deposits in Aave
    IAToken public immutable aToken;
    
    /// @notice Aave V3 Pool contract for deposits and withdrawals
    IPool public constant AAVE_POOL = IPool(0x87870Bca3F3fD6335C3F4ce8392D69350B4fA4E2);
    
    /// @notice Address that receives donation shares (yield)
    address public donationAddress;
    
    /// @notice Address authorized to call report() and update settings
    address public management;
    
    /// @dev ERC-20 token name
    string private _name;
    
    /// @dev ERC-20 token symbol
    string private _symbol;
    
    /// @dev ERC-20 decimals (matches USDC's 6 decimals)
    uint8 private constant _decimals = 6;
    
    /// @dev Total supply of vault shares
    uint256 private _totalSupply;
    
    /// @dev Mapping of user address to their share balance
    mapping(address => uint256) private _balances;
    
    /// @dev Mapping of owner to spender to approved amount (ERC-20 allowances)
    mapping(address => mapping(address => uint256)) private _allowances;
    
    /// @notice Total assets (USDC value) at last report - used for profit/loss calculation
    uint256 public lastTotalAssets;
    
    /// @notice Timestamp of the last report() call
    uint256 public lastReportTimestamp;
    
    // ============================================
    // EVENTS
    // ============================================
    
    /// @notice Emitted when profit is generated and donation shares are minted
    /// @param profit Amount of profit generated in USDC
    /// @param donationShares Amount of shares minted to donation address
    /// @param timestamp When the donation occurred
    event YieldDonated(uint256 profit, uint256 donationShares, uint256 timestamp);
    
    /// @notice Emitted when a loss occurs and donation shares are burned to cover it
    /// @param loss Amount of loss in USDC
    /// @param donationSharesBurned Amount of donation shares burned
    /// @param timestamp When the loss recovery occurred
    event LossRecovered(uint256 loss, uint256 donationSharesBurned, uint256 timestamp);
    
    /// @notice Emitted when the donation address is updated
    /// @param oldAddress Previous donation address
    /// @param newAddress New donation address
    event DonationAddressUpdated(address indexed oldAddress, address indexed newAddress);
    
    /// @notice Emitted when management address is updated
    /// @param oldManagement Previous management address
    /// @param newManagement New management address
    event ManagementUpdated(address indexed oldManagement, address indexed newManagement);
    
    // ============================================
    // MODIFIERS
    // ============================================
    
    modifier onlyManagement() {
        require(msg.sender == management, "Only management");
        _;
    }
    
    // ============================================
    // CONSTRUCTOR
    // ============================================
    
    /**
     * @notice Initializes the Aave Yield Strategy vault
     * @param _underlyingAsset Address of USDC token
     * @param _aToken Address of Aave V3 aUSDC token
     * @param _donationAddress Address that will receive donation shares (yield)
     * @param name_ ERC-20 name for the vault shares
     * @param symbol_ ERC-20 symbol for the vault shares
     * @dev Approves Aave Pool for unlimited USDC spending for gas efficiency
     */
    constructor(
        address _underlyingAsset,
        address _aToken,
        address _donationAddress,
        string memory name_,
        string memory symbol_
    ) {
        require(_underlyingAsset != address(0), "Invalid asset");
        require(_aToken != address(0), "Invalid aToken");
        require(_donationAddress != address(0), "Invalid donation address");
        
        underlyingAsset = IERC20(_underlyingAsset);
        aToken = IAToken(_aToken);
        donationAddress = _donationAddress;
        management = msg.sender;
        
        _name = name_;
        _symbol = symbol_;
        
        // Approve Aave Pool to spend our underlying assets
        underlyingAsset.approve(address(AAVE_POOL), type(uint256).max);
        
        lastReportTimestamp = block.timestamp;
    }
    
    // ============================================
    // ERC20 METADATA
    // ============================================
    
    function name() public view returns (string memory) {
        return _name;
    }
    
    function symbol() public view returns (string memory) {
        return _symbol;
    }
    
    function decimals() public pure returns (uint8) {
        return _decimals;
    }
    
    // ============================================
    // ERC20 CORE
    // ============================================
    
    function totalSupply() public view override returns (uint256) {
        return _totalSupply;
    }
    
    function balanceOf(address account) public view override returns (uint256) {
        return _balances[account];
    }
    
    function transfer(address to, uint256 amount) public override returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }
    
    function allowance(address owner, address spender) public view override returns (uint256) {
        return _allowances[owner][spender];
    }
    
    function approve(address spender, uint256 amount) public override returns (bool) {
        _approve(msg.sender, spender, amount);
        return true;
    }
    
    function transferFrom(address from, address to, uint256 amount) public override returns (bool) {
        uint256 currentAllowance = _allowances[from][msg.sender];
        require(currentAllowance >= amount, "Insufficient allowance");
        
        if (currentAllowance != type(uint256).max) {
            _approve(from, msg.sender, currentAllowance - amount);
        }
        
        _transfer(from, to, amount);
        return true;
    }
    
    // ============================================
    // ERC4626 VIEWS
    // ============================================
    
    function asset() public view override returns (address) {
        return address(underlyingAsset);
    }
    
    function totalAssets() public view override returns (uint256) {
        uint256 idle = underlyingAsset.balanceOf(address(this));
        uint256 deployed = aToken.balanceOf(address(this));
        return idle + deployed;
    }
    
    function convertToShares(uint256 assets) public view override returns (uint256) {
        uint256 supply = _totalSupply;
        if (supply == 0) {
            return assets;
        }
        return (assets * supply) / totalAssets();
    }
    
    function convertToAssets(uint256 shares) public view override returns (uint256) {
        uint256 supply = _totalSupply;
        if (supply == 0) {
            return shares;
        }
        return (shares * totalAssets()) / supply;
    }
    
    function maxDeposit(address) public pure override returns (uint256) {
        return type(uint256).max;
    }
    
    function previewDeposit(uint256 assets) public view override returns (uint256) {
        return convertToShares(assets);
    }
    
    function maxMint(address) public pure override returns (uint256) {
        return type(uint256).max;
    }
    
    function previewMint(uint256 shares) public view override returns (uint256) {
        return convertToAssets(shares);
    }
    
    function maxWithdraw(address owner) public view override returns (uint256) {
        return convertToAssets(_balances[owner]);
    }
    
    function previewWithdraw(uint256 assets) public view override returns (uint256) {
        return convertToShares(assets);
    }
    
    function maxRedeem(address owner) public view override returns (uint256) {
        return _balances[owner];
    }
    
    function previewRedeem(uint256 shares) public view override returns (uint256) {
        return convertToAssets(shares);
    }
    
    // ============================================
    // ERC4626 ACTIONS
    // ============================================
    
    /**
     * @notice Deposit USDC into the vault and receive shares
     * @param assets Amount of USDC to deposit
     * @param receiver Address that will receive the vault shares
     * @return shares Amount of shares minted to receiver
     * @dev Automatically deploys funds to Aave V3 for yield generation
     *      Emits Deposit event per ERC-4626 standard
     */
    function deposit(uint256 assets, address receiver) public override returns (uint256 shares) {
        require(assets > 0, "Zero assets");
        
        shares = previewDeposit(assets);
        
        // Transfer assets from caller
        underlyingAsset.transferFrom(msg.sender, address(this), assets);
        
        // Mint shares to receiver
        _mint(receiver, shares);
        
        // Deploy funds to Aave
        _deployFunds(assets);
        
        emit Deposit(msg.sender, receiver, assets, shares);
    }
    
    function mint(uint256 shares, address receiver) public override returns (uint256 assets) {
        require(shares > 0, "Zero shares");
        
        assets = previewMint(shares);
        
        // Transfer assets from caller
        underlyingAsset.transferFrom(msg.sender, address(this), assets);
        
        // Mint shares to receiver
        _mint(receiver, shares);
        
        // Deploy funds to Aave
        _deployFunds(assets);
        
        emit Deposit(msg.sender, receiver, assets, shares);
    }
    
    function withdraw(uint256 assets, address receiver, address owner) public override returns (uint256 shares) {
        require(assets > 0, "Zero assets");
        
        shares = previewWithdraw(assets);
        
        // Check allowance if caller is not owner
        if (msg.sender != owner) {
            uint256 currentAllowance = _allowances[owner][msg.sender];
            require(currentAllowance >= shares, "Insufficient allowance");
            if (currentAllowance != type(uint256).max) {
                _approve(owner, msg.sender, currentAllowance - shares);
            }
        }
        
        // Burn shares from owner
        _burn(owner, shares);
        
        // Free funds from Aave if needed
        uint256 idle = underlyingAsset.balanceOf(address(this));
        if (idle < assets) {
            _freeFunds(assets - idle);
        }
        
        // Transfer assets to receiver
        underlyingAsset.transfer(receiver, assets);
        
        emit Withdraw(msg.sender, receiver, owner, assets, shares);
    }
    
    function redeem(uint256 shares, address receiver, address owner) public override returns (uint256 assets) {
        require(shares > 0, "Zero shares");
        
        // Check allowance if caller is not owner
        if (msg.sender != owner) {
            uint256 currentAllowance = _allowances[owner][msg.sender];
            require(currentAllowance >= shares, "Insufficient allowance");
            if (currentAllowance != type(uint256).max) {
                _approve(owner, msg.sender, currentAllowance - shares);
            }
        }
        
        assets = previewRedeem(shares);
        
        // Burn shares from owner
        _burn(owner, shares);
        
        // Free funds from Aave if needed
        uint256 idle = underlyingAsset.balanceOf(address(this));
        if (idle < assets) {
            _freeFunds(assets - idle);
        }
        
        // Transfer assets to receiver
        underlyingAsset.transfer(receiver, assets);
        
        emit Withdraw(msg.sender, receiver, owner, assets, shares);
    }
    
    // ============================================
    // YIELD DONATING STRATEGY LOGIC (Octant v2 Pattern)
    // ============================================
    
    /**
     * @notice Report profit/loss and mint/burn donation shares (Octant YDS pattern)
     * @return profit Amount of profit generated since last report (in USDC)
     * @return loss Amount of loss incurred since last report (in USDC)
     * @dev This is the core Octant v2 Yield Donating Strategy implementation
     *      On first call, initializes baseline with no profit/loss
     *      On profit: Mints donation shares to donationAddress (yield donation)
     *      On loss: Burns donation shares to protect user principal
     *      Can be automated with Chainlink Keepers for fully autonomous operation
     *      Only callable by management to prevent manipulation
     */
    function report() external onlyManagement returns (uint256 profit, uint256 loss) {
        uint256 currentTotalAssets = totalAssets();
        uint256 previousTotalAssets = lastTotalAssets;
        
        // First report initialization
        if (previousTotalAssets == 0) {
            lastTotalAssets = currentTotalAssets;
            lastReportTimestamp = block.timestamp;
            return (0, 0);
        }
        
        // Calculate profit or loss
        if (currentTotalAssets > previousTotalAssets) {
            profit = currentTotalAssets - previousTotalAssets;
            
            // Mint donation shares representing the profit
            uint256 donationShares = convertToShares(profit);
            _mint(donationAddress, donationShares);
            
            emit YieldDonated(profit, donationShares, block.timestamp);
        } else if (currentTotalAssets < previousTotalAssets) {
            loss = previousTotalAssets - currentTotalAssets;
            
            // Burn donation shares to absorb the loss
            uint256 donationBalance = _balances[donationAddress];
            uint256 sharesToBurn = convertToShares(loss);
            
            if (donationBalance >= sharesToBurn) {
                // Donation buffer can fully absorb the loss
                _burn(donationAddress, sharesToBurn);
                emit LossRecovered(loss, sharesToBurn, block.timestamp);
            } else {
                // Burn all donation shares, remaining loss is socialized
                if (donationBalance > 0) {
                    _burn(donationAddress, donationBalance);
                    emit LossRecovered(loss, donationBalance, block.timestamp);
                }
            }
        }
        
        lastTotalAssets = totalAssets(); // Update after mint/burn
        lastReportTimestamp = block.timestamp;
    }
    
    /**
     * @notice Deploy funds to Aave
     */
    function _deployFunds(uint256 amount) internal {
        if (amount == 0) return;
        AAVE_POOL.supply(address(underlyingAsset), amount, address(this), 0);
    }
    
    /**
     * @notice Withdraw funds from Aave
     */
    function _freeFunds(uint256 amount) internal {
        if (amount == 0) return;
        AAVE_POOL.withdraw(address(underlyingAsset), amount, address(this));
    }
    
    // ============================================
    // ADMIN FUNCTIONS
    // ============================================
    
    function updateDonationAddress(address newDonationAddress) external onlyManagement {
        require(newDonationAddress != address(0), "Invalid address");
        emit DonationAddressUpdated(donationAddress, newDonationAddress);
        donationAddress = newDonationAddress;
    }
    
    function updateManagement(address newManagement) external onlyManagement {
        require(newManagement != address(0), "Invalid address");
        emit ManagementUpdated(management, newManagement);
        management = newManagement;
    }
    
    // ============================================
    // INTERNAL HELPERS
    // ============================================
    
    function _mint(address to, uint256 amount) internal {
        _totalSupply += amount;
        _balances[to] += amount;
        emit Transfer(address(0), to, amount);
    }
    
    function _burn(address from, uint256 amount) internal {
        _balances[from] -= amount;
        _totalSupply -= amount;
        emit Transfer(from, address(0), amount);
    }
    
    function _transfer(address from, address to, uint256 amount) internal {
        require(to != address(0), "Transfer to zero address");
        
        uint256 fromBalance = _balances[from];
        require(fromBalance >= amount, "Insufficient balance");
        
        _balances[from] = fromBalance - amount;
        _balances[to] += amount;
        
        emit Transfer(from, to, amount);
    }
    
    function _approve(address owner, address spender, uint256 amount) internal {
        _allowances[owner][spender] = amount;
        emit Approval(owner, spender, amount);
    }
}
