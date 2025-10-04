// 补强 HRE 的类型（运行时本就有 hre.ethers，这里仅让 TS 别报错）
import "hardhat/types/runtime";

declare module "hardhat/types/runtime" {
  interface HardhatRuntimeEnvironment {
    // 如需更严格的类型，可换成：ethers: typeof import("ethers");
    ethers: any;
  }
}
