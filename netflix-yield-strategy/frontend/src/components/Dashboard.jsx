import { ConnectButton } from "@rainbow-me/rainbowkit";
import {
  useAccount,
  useReadContract,
  useWriteContract,
  useWaitForTransactionReceipt,
} from "wagmi";
import { parseUnits, formatUnits } from "viem";
import { useState, useEffect } from "react";
import {
  ADDRESSES,
  STRATEGY_ABI,
  PROCESSOR_ABI,
  ERC20_ABI,
} from "../constants";

export default function Dashboard() {
  const { address, chain } = useAccount();
  const [depositAmount, setDepositAmount] = useState("");
  const [withdrawAmount, setWithdrawAmount] = useState("");

  // Get contract addresses for current chain
  const contracts = ADDRESSES[chain?.id] || ADDRESSES[1];

  // Read USDC balance
  const {
    data: usdcBalance,
    isLoading: loadingBalance,
    error: balanceError,
  } = useReadContract({
    address: contracts.USDC,
    abi: ERC20_ABI,
    functionName: "balanceOf",
    args: address ? [address] : undefined,
    query: {
      enabled: !!address,
      refetchInterval: 5000, // Refetch every 5 seconds
    },
  });

  // Read USDC allowance
  const { data: usdcAllowance } = useReadContract({
    address: contracts.USDC,
    abi: ERC20_ABI,
    functionName: "allowance",
    args: address ? [address, contracts.STRATEGY] : undefined,
    query: {
      enabled: !!address,
      refetchInterval: 5000,
    },
  });

  // Read user's strategy shares
  const { data: userShares } = useReadContract({
    address: contracts.STRATEGY,
    abi: STRATEGY_ABI,
    functionName: "balanceOf",
    args: address ? [address] : undefined,
    query: {
      enabled: !!address,
      refetchInterval: 5000,
    },
  });

  // Read user's share value in USDC
  const { data: userShareValue } = useReadContract({
    address: contracts.STRATEGY,
    abi: STRATEGY_ABI,
    functionName: "convertToAssets",
    args: [userShares || 0n],
    query: {
      enabled: !!address && !!userShares && userShares > 0n,
      refetchInterval: 5000,
    },
  });

  // Read total assets in strategy
  const { data: totalAssets } = useReadContract({
    address: contracts.STRATEGY,
    abi: STRATEGY_ABI,
    functionName: "totalAssets",
    query: {
      refetchInterval: 5000,
    },
  });

  // Read donation yield balance
  const { data: yieldBalance } = useReadContract({
    address: contracts.PROCESSOR,
    abi: PROCESSOR_ABI,
    functionName: "currentYieldBalance",
    query: {
      refetchInterval: 5000,
    },
  });

  // Read months funded
  const { data: monthsFunded } = useReadContract({
    address: contracts.PROCESSOR,
    abi: PROCESSOR_ABI,
    functionName: "monthsFunded",
    query: {
      refetchInterval: 5000,
    },
  });

  // Read monthly cost
  const { data: monthlyCost } = useReadContract({
    address: contracts.PROCESSOR,
    abi: PROCESSOR_ABI,
    functionName: "monthlySubscriptionCost",
    query: {
      refetchInterval: 5000,
    },
  });

  // Read last payment time
  const { data: lastPaymentTime } = useReadContract({
    address: contracts.PROCESSOR,
    abi: PROCESSOR_ABI,
    functionName: "lastPaymentTime",
    query: {
      refetchInterval: 5000,
    },
  });

  // Write contracts
  const {
    writeContract: approve,
    data: approveHash,
    error: approveError,
  } = useWriteContract();
  const {
    writeContract: deposit,
    data: depositHash,
    error: depositError,
  } = useWriteContract();
  const {
    writeContract: withdraw,
    data: withdrawHash,
    error: withdrawError,
  } = useWriteContract();
  const {
    writeContract: report,
    data: reportHash,
    error: reportError,
  } = useWriteContract();
  const {
    writeContract: processPayment,
    data: paymentHash,
    error: paymentError,
  } = useWriteContract();

  // Debug logging
  useEffect(() => {
    if (address) {
      console.log(" Connected Address:", address);
      console.log(" Chain ID:", chain?.id);
      console.log(" Contract Addresses:", contracts);
    }
  }, [address, chain, contracts]);

  useEffect(() => {
    if (usdcBalance !== undefined) {
      console.log("USDC Balance (raw):", usdcBalance?.toString());
      console.log(
        "USDC Balance (formatted):",
        usdcBalance ? formatUnits(usdcBalance, 6) : "0"
      );
    }
    if (balanceError) {
      console.error(" Balance Error:", balanceError);
    }
  }, [usdcBalance, balanceError]);

  useEffect(() => {
    if (approveError) console.error("Approve Error:", approveError);
    if (depositError) console.error("Deposit Error:", depositError);
    if (withdrawError) console.error("Withdraw Error:", withdrawError);
    if (reportError) console.error("Report Error:", reportError);
    if (paymentError) console.error("Payment Error:", paymentError);
  }, [approveError, depositError, withdrawError, reportError, paymentError]);

  // Wait for transactions
  const { isLoading: isApproving } = useWaitForTransactionReceipt({
    hash: approveHash,
  });
  const { isLoading: isDepositing } = useWaitForTransactionReceipt({
    hash: depositHash,
  });
  const { isLoading: isWithdrawing } = useWaitForTransactionReceipt({
    hash: withdrawHash,
  });
  const { isLoading: isReporting } = useWaitForTransactionReceipt({
    hash: reportHash,
  });
  const { isLoading: isProcessing } = useWaitForTransactionReceipt({
    hash: paymentHash,
  });

  // Handle approve
  const handleApprove = () => {
    approve({
      address: contracts.USDC,
      abi: ERC20_ABI,
      functionName: "approve",
      args: [contracts.STRATEGY, parseUnits("1000000", 6)], // Approve 1M USDC
    });
  };

  // Handle deposit
  const handleDeposit = () => {
    if (!depositAmount) return;
    console.log("Depositing:", depositAmount, "USDC");
    console.log("Contract address:", contracts.STRATEGY);
    console.log("User address:", address);
    try {
      deposit({
        address: contracts.STRATEGY,
        abi: STRATEGY_ABI,
        functionName: "deposit",
        args: [parseUnits(depositAmount, 6), address],
      });
    } catch (error) {
      console.error("Deposit error:", error);
    }
  };

  // Handle withdraw
  const handleWithdraw = () => {
    if (!withdrawAmount) return;
    withdraw({
      address: contracts.STRATEGY,
      abi: STRATEGY_ABI,
      functionName: "withdraw",
      args: [parseUnits(withdrawAmount, 6), address, address],
    });
  };

  // Handle report (harvest yield)
  const handleReport = () => {
    report({
      address: contracts.STRATEGY,
      abi: STRATEGY_ABI,
      functionName: "report",
    });
  };

  // Handle payment
  const handleProcessPayment = () => {
    processPayment({
      address: contracts.PROCESSOR,
      abi: PROCESSOR_ABI,
      functionName: "processMonthlyPayment",
    });
  };

  // Calculate next payment date
  const nextPaymentDate = lastPaymentTime
    ? new Date((Number(lastPaymentTime) + 30 * 24 * 60 * 60) * 1000)
    : new Date();

  const canPayNow = lastPaymentTime
    ? Date.now() > (Number(lastPaymentTime) + 30 * 24 * 60 * 60) * 1000
    : false;

  return (
    <div className="min-h-screen p-8">
      <div className="max-w-6xl mx-auto">
        {/* Header */}
        <div className="flex justify-between items-center mb-8">
          <div>
            <h1 className="text-4xl font-bold text-netflix mb-2">
              Netflix Yield Strategy
            </h1>
            <p className="text-gray-400">
              Pay your Netflix subscription with DeFi yield
            </p>
          </div>
          <ConnectButton />
        </div>

        {!address ? (
          <div className="bg-gray-800 rounded-lg p-12 text-center">
            <h2 className="text-2xl mb-4">Connect Your Wallet</h2>
            <p className="text-gray-400">
              Connect your wallet to start earning yield for Netflix
            </p>
          </div>
        ) : (
          <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
            {/* Stats Cards */}
            <div className="bg-gray-800 rounded-lg p-6">
              <h3 className="text-xl font-bold mb-4">📊 Your Stats</h3>
              <div className="space-y-3">
                <div className="flex justify-between">
                  <span className="text-gray-400">USDC Balance:</span>
                  <span className="font-mono">
                    {usdcBalance ? formatUnits(usdcBalance, 6) : "0"} USDC
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-gray-400">Deposited:</span>
                  <span className="font-mono">
                    {userShareValue ? formatUnits(userShareValue, 6) : "0"} USDC
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-gray-400">Your Shares:</span>
                  <span className="font-mono">
                    {userShares ? formatUnits(userShares, 6) : "0"}
                  </span>
                </div>
              </div>
            </div>

            <div className="bg-gray-800 rounded-lg p-6">
              <h3 className="text-xl font-bold mb-4">Yield Stats</h3>
              <div className="space-y-3">
                <div className="flex justify-between">
                  <span className="text-gray-400">Total TVL:</span>
                  <span className="font-mono">
                    {totalAssets ? formatUnits(totalAssets, 6) : "0"} USDC
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-gray-400">Yield Generated:</span>
                  <span className="font-mono text-green-400">
                    {yieldBalance ? formatUnits(yieldBalance, 6) : "0"} USDC
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-gray-400">Months Funded:</span>
                  <span className="font-mono text-netflix">
                    {monthsFunded ? monthsFunded.toString() : "0"} months
                  </span>
                </div>
              </div>
            </div>

            {/* Deposit Card */}
            <div className="bg-gray-800 rounded-lg p-6">
              <h3 className="text-xl font-bold mb-4">Deposit USDC</h3>

              {!usdcAllowance || usdcAllowance < parseUnits("1000", 6) ? (
                <button
                  onClick={handleApprove}
                  disabled={isApproving}
                  className="w-full bg-blue-600 hover:bg-blue-700 disabled:bg-gray-600 text-white py-3 rounded-lg font-bold transition"
                >
                  {isApproving ? "Approving..." : "Approve USDC"}
                </button>
              ) : (
                <div className="space-y-4">
                  <input
                    type="number"
                    placeholder="Amount (USDC)"
                    value={depositAmount}
                    onChange={(e) => setDepositAmount(e.target.value)}
                    className="w-full bg-gray-700 text-white px-4 py-3 rounded-lg focus:outline-none focus:ring-2 focus:ring-netflix"
                  />
                  <button
                    onClick={handleDeposit}
                    disabled={isDepositing || !depositAmount}
                    className="w-full bg-netflix hover:bg-red-700 disabled:bg-gray-600 text-white py-3 rounded-lg font-bold transition"
                  >
                    {isDepositing ? "Depositing..." : "Deposit"}
                  </button>
                  <p className="text-sm text-gray-400 text-center">
                    Deposit $3,600 to generate ~$15/month at 5% APY
                  </p>
                </div>
              )}
            </div>

            {/* Withdraw Card */}
            <div className="bg-gray-800 rounded-lg p-6">
              <h3 className="text-xl font-bold mb-4">Withdraw USDC</h3>
              <div className="space-y-4">
                <input
                  type="number"
                  placeholder="Amount (USDC)"
                  value={withdrawAmount}
                  onChange={(e) => setWithdrawAmount(e.target.value)}
                  className="w-full bg-gray-700 text-white px-4 py-3 rounded-lg focus:outline-none focus:ring-2 focus:ring-netflix"
                />
                <button
                  onClick={handleWithdraw}
                  disabled={isWithdrawing || !withdrawAmount}
                  className="w-full bg-yellow-600 hover:bg-yellow-700 disabled:bg-gray-600 text-white py-3 rounded-lg font-bold transition"
                >
                  {isWithdrawing ? "Withdrawing..." : "Withdraw"}
                </button>
                <p className="text-sm text-gray-400 text-center">
                  Your principal is protected, yield goes to Netflix
                </p>
              </div>
            </div>

            {/* Report Yield Card */}
            <div className="bg-gray-800 rounded-lg p-6">
              <h3 className="text-xl font-bold mb-4">Harvest Yield</h3>
              <button
                onClick={handleReport}
                disabled={isReporting}
                className="w-full bg-green-600 hover:bg-green-700 disabled:bg-gray-600 text-white py-3 rounded-lg font-bold transition"
              >
                {isReporting ? "Harvesting..." : "Report & Harvest Yield"}
              </button>
              <p className="text-sm text-gray-400 mt-4 text-center">
                Call this to calculate and donate new yield
              </p>
            </div>

            {/* Payment Card */}
            <div className="bg-gray-800 rounded-lg p-6">
              <h3 className="text-xl font-bold mb-4">Netflix Payment</h3>
              <div className="space-y-4">
                <div className="bg-gray-700 rounded-lg p-4">
                  <div className="flex justify-between mb-2">
                    <span className="text-gray-400">Monthly Cost:</span>
                    <span className="font-mono">
                      {monthlyCost ? formatUnits(monthlyCost, 6) : "15"} USDC
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-gray-400">Next Payment:</span>
                    <span className="font-mono text-sm">
                      {nextPaymentDate.toLocaleDateString()}
                    </span>
                  </div>
                </div>
                <button
                  onClick={handleProcessPayment}
                  disabled={isProcessing || !canPayNow}
                  className="w-full bg-netflix hover:bg-red-700 disabled:bg-gray-600 text-white py-3 rounded-lg font-bold transition"
                >
                  {isProcessing
                    ? "Processing..."
                    : canPayNow
                    ? "Process Payment"
                    : "Wait 30 Days"}
                </button>
                <p className="text-sm text-gray-400 text-center">
                  {canPayNow
                    ? "Payment ready!"
                    : " Wait for next payment window"}
                </p>
              </div>
            </div>
          </div>
        )}

        {/* How It Works */}
        <div className="mt-12 bg-gray-800 rounded-lg p-8">
          <h2 className="text-2xl font-bold mb-6 text-center">How It Works</h2>
          <div className="grid grid-cols-1 md:grid-cols-4 gap-6">
            <div className="text-center">
              <div className="text-4xl mb-3">1️</div>
              <h3 className="font-bold mb-2">Deposit USDC</h3>
              <p className="text-sm text-gray-400">
                Deposit your USDC into the strategy vault
              </p>
            </div>
            <div className="text-center">
              <div className="text-4xl mb-3">2️</div>
              <h3 className="font-bold mb-2">Earn on Aave</h3>
              <p className="text-sm text-gray-400">
                USDC is deposited to Aave V3 to earn yield
              </p>
            </div>
            <div className="text-center">
              <div className="text-4xl mb-3">3️</div>
              <h3 className="font-bold mb-2">Harvest Yield</h3>
              <p className="text-sm text-gray-400">
                Yield is donated to payment processor
              </p>
            </div>
            <div className="text-center">
              <div className="text-4xl mb-3">4️</div>
              <h3 className="font-bold mb-2">Pay Netflix</h3>
              <p className="text-sm text-gray-400">
                $15 paid monthly from yield automatically
              </p>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
