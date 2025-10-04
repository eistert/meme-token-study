import { HardhatUserConfig } from "hardhat/config";
import "@nomicfoundation/hardhat-toolbox";  // 你现在是 Hardhat 2
import "@typechain/hardhat";
import "@openzeppelin/hardhat-upgrades";

const config: HardhatUserConfig = {
  solidity: {
    compilers: [
      { version: "0.8.20" },  // 你的 Stage1/自写合约
      { version: "0.8.22" }   // 供 OZ v5 的 ^0.8.21/^0.8.22 使用（0.8.23 也行）
    ],
  },
  typechain: { outDir: "typechain-types", target: "ethers-v6" },
};

export default config;
