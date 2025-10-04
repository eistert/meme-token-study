import { expect } from "chai";
import { ethers, upgrades } from "hardhat";
import {
    Stage2Token,
    Stage2TokenV2,
    ZeroTax,
    FlatTax,
    Stage2Token__factory,
    Stage2TokenV2__factory,
    ZeroTax__factory,
    FlatTax__factory,
} from "../../typechain-types";

describe("Stage2: UUPS + 权限 + 税策略", () => {
    it("部署UUPS + 切换税策略 + 升级V2", async () => {
        const [deployer, fee, user, pair] = await ethers.getSigners();

        // 1) 部署 UUPS 代理（V1）
        const Stage2F = (await ethers.getContractFactory("Stage2Token")) as Stage2Token__factory;
        const proxy = (await upgrades.deployProxy(
            Stage2F,
            ["MemeStage2", "MS2", ethers.parseEther("1000"), fee.address],
            { kind: "uups" }
        )) as unknown as Stage2Token;
        await proxy.waitForDeployment();

        // 基础检查
        expect(await proxy.name()).to.eq("MemeStage2");
        expect(await proxy.balanceOf(deployer.address)).to.eq(ethers.parseEther("1000"));

        // 2) 设置开盘 & 限仓（沿用 Stage1 语义）
        await proxy.connect(deployer).setUniswapV2Pair(pair.address);

        // ethers.parseEther 不支持科学计数法字符串。"1e18" 会抛 invalid FixedNumber string value。
        // 你只是想把上限设得“超大”，直接用 ethers.MaxUint256 就行
        // await proxy.connect(deployer).setLimits(true, ethers.parseEther("0"), ethers.parseEther("1e18"));

        await proxy.connect(deployer).setLimits(true, ethers.parseEther("0"), ethers.MaxUint256);


        // 3) 注入税策略：ZeroTax -> FlatTax(3%)
        const ZeroF = (await ethers.getContractFactory("ZeroTax")) as ZeroTax__factory;
        const zero = (await ZeroF.deploy()) as unknown as ZeroTax;
        await zero.waitForDeployment();
        await proxy.connect(deployer).setTaxHandler(await zero.getAddress());

        // ZeroTax 下：转账不扣税
        await expect(proxy.connect(deployer).transfer(user.address, ethers.parseEther("100"))).to.emit(proxy, "Transfer");
        expect(await proxy.balanceOf(user.address)).to.eq(ethers.parseEther("100"));
        expect(await proxy.balanceOf(fee.address)).to.eq(0);

        // 切 FlatTax(3%)
        const FlatF = (await ethers.getContractFactory("FlatTax")) as FlatTax__factory;
        const flat3 = (await FlatF.deploy(300)) as unknown as FlatTax; // 3% = 300bps
        await flat3.waitForDeployment();
        await proxy.connect(deployer).setTaxHandler(await flat3.getAddress());

        // 再转 100：user 收到 97，fee 收到 3
        await expect(proxy.connect(deployer).transfer(user.address, ethers.parseEther("100"))).to.emit(proxy, "Transfer");
        expect(await proxy.balanceOf(user.address)).to.eq(ethers.parseEther("197")); // 100 + 97
        expect(await proxy.balanceOf(fee.address)).to.eq(ethers.parseEther("3"));

        // 4) 升级到 V2（保持状态不变）
        const Stage2V2F = (await ethers.getContractFactory("Stage2TokenV2")) as Stage2TokenV2__factory;
        const proxyV2 = (await upgrades.upgradeProxy(await proxy.getAddress(), Stage2V2F)) as unknown as Stage2TokenV2;

        // 新增方法可用，且余额/总量/策略仍在
        expect(await proxyV2.version()).to.eq("v2");
        expect(await proxyV2.balanceOf(user.address)).to.eq(ethers.parseEther("197"));
        expect(await proxyV2.balanceOf(fee.address)).to.eq(ethers.parseEther("3"));

        // V2 新增 burn
        await expect(proxyV2.connect(user).burn(ethers.parseEther("10"))).to.emit(proxyV2, "Transfer");
        expect(await proxyV2.balanceOf(user.address)).to.eq(ethers.parseEther("187"));
    });

    it("权限收口: 非owner不能改策略/升级", async () => {
        const [deployer, fee, attacker] = await ethers.getSigners();

        const Stage2F = (await ethers.getContractFactory("Stage2Token")) as Stage2Token__factory;
        const proxy = (await upgrades.deployProxy(
            Stage2F,
            ["MemeStage2", "MS2", ethers.parseEther("1000"), fee.address],
            { kind: "uups" }
        )) as unknown as Stage2Token;
        await proxy.waitForDeployment();

        const ZeroF = (await ethers.getContractFactory("ZeroTax")) as ZeroTax__factory;
        const zero = (await ZeroF.deploy()) as unknown as ZeroTax;
        await zero.waitForDeployment();

        // await expect(proxy.connect(attacker).setTaxHandler(await zero.getAddress()))
        //   .to.be.revertedWith("Ownable: caller is not the owner");

        await expect(proxy.connect(attacker).setTaxHandler(await zero.getAddress()))
            .to.be.revertedWithCustomError(proxy, "OwnableUnauthorizedAccount")
            .withArgs(attacker.address);


    });
});
