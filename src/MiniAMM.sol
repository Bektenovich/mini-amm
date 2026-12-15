// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/// @title MiniAMM — a constant-product market maker (Uniswap V2 idea) for ONE pair of tokens (STUDENT STARTER)
/// @notice x * y = k. Liquidity providers deposit both tokens and receive LP shares (this contract IS the LP token).
///         Traders swap one token for the other and pay a 0.3% fee that stays in the pool.
contract MiniAMM is ERC20, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // ============================================================
    //  PROVIDED PART (identical to the student starter file)
    // ============================================================
    uint256 public constant MINIMUM_LIQUIDITY = 1000;   // shares locked forever at the first deposit
    address public constant DEAD = address(0xdEaD);     // where the locked shares live
    uint256 public constant FEE_NUMERATOR = 997;        // 0.3% fee  ->  trader keeps 997/1000 of the input
    uint256 public constant FEE_DENOMINATOR = 1000;

    IERC20 public immutable tokenA;
    IERC20 public immutable tokenB;
    uint256 public reserveA;    // the pool's INTERNAL accounting of tokenA (not balanceOf!)
    uint256 public reserveB;

    event LiquidityAdded(address indexed provider, uint256 amountA, uint256 amountB, uint256 shares);
    event LiquidityRemoved(address indexed provider, uint256 amountA, uint256 amountB, uint256 shares);
    event Swap(address indexed sender, address indexed tokenIn, uint256 amountIn, uint256 amountOut, address indexed to);

    constructor(IERC20 a, IERC20 b) ERC20("MiniAMM LP", "MLP") {
        require(address(a) != address(0) && address(b) != address(0), "zero token");
        require(address(a) != address(b), "identical tokens");
        tokenA = a;
        tokenB = b;
    }

    // ============================================================
    //  YOUR CODE STARTS HERE
    // ============================================================

    /// @notice Quote the proportional amount of the other token.
    /// @param amountIn Input amount.
    /// @param reserveIn Input reserve.
    /// @param reserveOut Output reserve.
    function quote(uint256 amountIn, uint256 reserveIn, uint256 reserveOut) public pure returns (uint256) {
        require(amountIn > 0 && reserveIn > 0 && reserveOut > 0, "invalid quote");
        return Math.mulDiv(amountIn, reserveOut, reserveIn);
    }

    /// @notice Calculate output after a 0.3 percent input fee.
    /// @param amountIn Input amount.
    /// @param reserveIn Input reserve.
    /// @param reserveOut Output reserve.
    function getAmountOut(uint256 amountIn, uint256 reserveIn, uint256 reserveOut) public pure returns (uint256) {
        require(amountIn > 0 && reserveIn > 0 && reserveOut > 0, "invalid swap");
        uint256 feeInput = amountIn * FEE_NUMERATOR;
        return Math.mulDiv(feeInput, reserveOut, reserveIn * FEE_DENOMINATOR + feeInput);
    }

    /// @notice Deposit proportional liquidity and mint LP shares.
    /// @param amountADesired Maximum token A input.
    /// @param amountBDesired Maximum token B input.
    /// @param minShares Minimum acceptable LP shares.
    function addLiquidity(uint256 amountADesired, uint256 amountBDesired, uint256 minShares)
        external nonReentrant returns (uint256 usedA, uint256 usedB, uint256 shares)
    {
        require(amountADesired > 0 && amountBDesired > 0, "zero amount");
        uint256 supply = totalSupply();
        if (supply == 0) {
            (usedA, usedB) = (amountADesired, amountBDesired);
            uint256 root = Math.sqrt(usedA * usedB);
            require(root > MINIMUM_LIQUIDITY, "initial liquidity too low");
            shares = root - MINIMUM_LIQUIDITY;
        } else {
            uint256 optimalB = quote(amountADesired, reserveA, reserveB);
            if (optimalB <= amountBDesired) (usedA, usedB) = (amountADesired, optimalB);
            else (usedA, usedB) = (quote(amountBDesired, reserveB, reserveA), amountBDesired);
            shares = Math.min(Math.mulDiv(usedA, supply, reserveA), Math.mulDiv(usedB, supply, reserveB));
        }
        require(shares > 0 && shares >= minShares, "insufficient shares");
        tokenA.safeTransferFrom(msg.sender, address(this), usedA);
        tokenB.safeTransferFrom(msg.sender, address(this), usedB);
        if (supply == 0) _mint(DEAD, MINIMUM_LIQUIDITY);
        _mint(msg.sender, shares);
        reserveA += usedA;
        reserveB += usedB;
        emit LiquidityAdded(msg.sender, usedA, usedB, shares);
    }

    /// @notice Burn LP shares for proportional reserves.
    /// @param shares Shares to burn.
    /// @param minAmountA Minimum A output.
    /// @param minAmountB Minimum B output.
    function removeLiquidity(uint256 shares, uint256 minAmountA, uint256 minAmountB)
        external nonReentrant returns (uint256 amountA, uint256 amountB)
    {
        require(shares > 0 && totalSupply() > 0, "zero shares");
        amountA = Math.mulDiv(shares, reserveA, totalSupply());
        amountB = Math.mulDiv(shares, reserveB, totalSupply());
        require(amountA > 0 && amountB > 0 && amountA >= minAmountA && amountB >= minAmountB, "insufficient output");
        _burn(msg.sender, shares);
        reserveA -= amountA;
        reserveB -= amountB;
        tokenA.safeTransfer(msg.sender, amountA);
        tokenB.safeTransfer(msg.sender, amountB);
        emit LiquidityRemoved(msg.sender, amountA, amountB, shares);
    }

    /// @notice Swap exact input for output sent to the recipient.
    /// @param tokenIn Input token.
    /// @param amountIn Exact input amount.
    /// @param minAmountOut Minimum output.
    /// @param to Recipient.
    function swap(IERC20 tokenIn, uint256 amountIn, uint256 minAmountOut, address to)
        external nonReentrant returns (uint256 amountOut)
    {
        require((tokenIn == tokenA || tokenIn == tokenB) && to != address(0), "invalid swap");
        bool aToB = tokenIn == tokenA;
        amountOut = aToB ? getAmountOut(amountIn, reserveA, reserveB) : getAmountOut(amountIn, reserveB, reserveA);
        require(amountOut > 0 && amountOut >= minAmountOut, "insufficient output");
        tokenIn.safeTransferFrom(msg.sender, address(this), amountIn);
        if (aToB) {
            reserveA += amountIn;
            reserveB -= amountOut;
            tokenB.safeTransfer(to, amountOut);
        } else {
            reserveB += amountIn;
            reserveA -= amountOut;
            tokenA.safeTransfer(to, amountOut);
        }
        emit Swap(msg.sender, address(tokenIn), amountIn, amountOut, to);
    }

    /// @notice Calculate required input for a desired output, rounded up.
    /// @param amountOut Desired output.
    /// @param reserveIn Input reserve.
    /// @param reserveOut Output reserve.
    function getAmountIn(uint256 amountOut, uint256 reserveIn, uint256 reserveOut) public pure returns (uint256) {
        require(amountOut > 0 && reserveIn > 0 && amountOut < reserveOut, "invalid output");
        return Math.mulDiv(reserveIn, amountOut * FEE_DENOMINATOR, (reserveOut - amountOut) * FEE_NUMERATOR) + 1;
    }

    /// @notice Adopt actual token balances as reserves.
    function sync() external nonReentrant {
        reserveA = tokenA.balanceOf(address(this));
        reserveB = tokenB.balanceOf(address(this));
    }

    /// @notice Send excess balances without changing reserves.
    /// @param to Recipient of surplus tokens.
    function skim(address to) external nonReentrant {
        require(to != address(0), "zero recipient");
        uint256 excessA = tokenA.balanceOf(address(this)) - reserveA;
        uint256 excessB = tokenB.balanceOf(address(this)) - reserveB;
        if (excessA > 0) tokenA.safeTransfer(to, excessA);
        if (excessB > 0) tokenB.safeTransfer(to, excessB);
    }
}
