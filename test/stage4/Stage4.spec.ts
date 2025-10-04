import { expect } from "chai";
import { ethers, upgrades } from "hardhat";
import type {
    Stage4Token, Stage4Token__factory,
    TriBandTax, TriBandTax__factory,
    SimpleTreasuryV2, SimpleTreasuryV2__factory,
    MaliciousTreasury, MaliciousTreasury__factory
} from "../../typechain-types";

describe("Stage4: 安全与测试", () => {

    async function deploySafeStack() {
        const [deployer, marketing, user, pair] = await ethers.getSigners();

        const T = (await ethers.getContractFactory("Stage4Token")) as Stage4Token__factory;
        const token = (await upgrades.deployProxy(T, ["MemeStage4", "MS4", ethers.parseEther("1000")], { kind: "uups" })) as unknown as Stage4Token;
        await token.waitForDeployment();
        // await token.initializeStage4(); // 已被 initialize 覆盖，无需再调用

        const TreasuryF: SimpleTreasuryV2__factory = await ethers.getContractFactory("SimpleTreasuryV2") as any;
        const treasury = (await TreasuryF.deploy(marketing.address, 1000, 2000)) as unknown as SimpleTreasuryV2;
        await treasury.waitForDeployment();

        const TaxF = (await ethers.getContractFactory("TriBandTax")) as TriBandTax__factory;
        const tax = (await TaxF.deploy(pair.address, 300, 500, 0)) as unknown as TriBandTax;
        await tax.waitForDeployment();

        await token.setUniswapV2Pair(pair.address);
        await token.setTreasuryHandler(await treasury.getAddress());
        await token.setTaxHandler(await tax.getAddress());
        await tax.setExempt(deployer.address, true); // 备货不收税
        await token.transfer(pair.address, ethers.parseEther("500"));

        return { token, treasury, tax, signers: { deployer, marketing, user, pair } };
    }

    it("暂停：pause 后 transfer/transferFrom 一律拒绝（EnforcedPause）", async () => {
        const { token, signers: { user, pair } } = await deploySafeStack();

        await token.pause();

        await expect(token.transfer(user.address, 1n)).to.be.revertedWithCustomError(token, "EnforcedPause");
        await expect(token.connect(pair).transfer(user.address, 1n)).to.be.revertedWithCustomError(token, "EnforcedPause");

        await token.unpause();
        await expect(token.transfer(user.address, 1n)).to.emit(token, "Transfer"); // 恢复正常
    });

    it("黑名单：被拉黑的地址不能发出或接收", async () => {
        const { token, signers: { user, pair } } = await deploySafeStack();
        await token.setBlacklist(user.address, true);

        // pair -> user（买入）应失败
        await expect(token.connect(pair).transfer(user.address, 1n)).to.be.revertedWith("blacklisted");

        // 解除黑名单后可成功
        await token.setBlacklist(user.address, false);
        await expect(token.connect(pair).transfer(user.address, 1n)).to.emit(token, "Transfer");

        // user -> pair（卖出）也会被黑名单阻断
        await token.setBlacklist(user.address, true);
        await expect(token.connect(user).transfer(pair.address, 1n)).to.be.revertedWith("blacklisted");
    });

    it("重入阻断：恶意国库在 after 回调里再次转账触发 nonReentrant", async () => {
        const [deployer, marketing, user, pair, attackerRecv] = await ethers.getSigners();

        // 部署 Token
        const T = (await ethers.getContractFactory("Stage4Token")) as Stage4Token__factory;
        const token = (await upgrades.deployProxy(T, ["MemeStage4", "MS4", ethers.parseEther("1000")], { kind: "uups" })) as unknown as Stage4Token;
        await token.waitForDeployment();
        // await token.initializeStage4(); // 已被 initialize 覆盖，无需再调用

        // 部署恶意国库（在 after 中对 token 再次发起 transfer）
        const MalTF = (await ethers.getContractFactory("MaliciousTreasury")) as MaliciousTreasury__factory;
        const malTreasury = (await MalTF.deploy(attackerRecv.address, 1n)) as unknown as MaliciousTreasury;
        await malTreasury.waitForDeployment();

        // 税策略 + 绑定
        const TaxF = (await ethers.getContractFactory("TriBandTax")) as TriBandTax__factory;
        const tax = (await TaxF.deploy(pair.address, 300, 500, 0)) as unknown as TriBandTax; // 任意税率
        await tax.waitForDeployment();

        await token.setUniswapV2Pair(pair.address);
        await token.setTreasuryHandler(await malTreasury.getAddress());
        await token.setTaxHandler(await tax.getAddress());

        // 备货
        await tax.setExempt(deployer.address, true);
        await token.transfer(pair.address, ethers.parseEther("10"));

        // 触发一次买入，after 回调里将尝试重入 token.transfer(...) → 应因 nonReentrant 而整体 revert
        await expect(token.connect(pair).transfer(user.address, ethers.parseEther("1")))
            .to.be.revertedWithCustomError(token, "ReentrancyGuardReentrantCall");
    });

    it("边界：税率 bps 必须 <= 10000；小额按向下取整", async () => {
        const TaxF = (await ethers.getContractFactory("TriBandTax")) as TriBandTax__factory;
        await expect(TaxF.deploy(ethers.ZeroAddress, 10001, 0, 0)).to.be.revertedWith("bps>10000");
        await expect(TaxF.deploy(ethers.ZeroAddress, 0, 10001, 0)).to.be.revertedWith("bps>10000");

        // 小额取整：1 wei 金额、3% 税 -> 税=0
        const tax = (await TaxF.deploy(ethers.ZeroAddress, 300, 0, 0)) as unknown as TriBandTax;

        // expect(await tax.getTax(ethers.ZeroAddress, ethers.getAddress("0x1"), 1n)).to.eq(0n);
        // 改成（随便一个有效地址）
        const SOME_ADDR = "0x0000000000000000000000000000000000000001";
        expect(await tax.getTax(ethers.ZeroAddress, SOME_ADDR, 1n)).to.eq(0n);

    });

    it("对账：累计烧毁量 == 初始总量 - 当前总量（检验 AfterHandled 事件）", async () => {
        const { token, treasury, tax, signers: { user, pair } } = await deploySafeStack();

        const ts0 = await token.totalSupply();

        // 触发两次买入 & 一次卖出
        await token.connect(pair).transfer(user.address, ethers.parseEther("10")); // buy 3% tax
        await token.connect(pair).transfer(user.address, ethers.parseEther("5"));
        await token.connect(user).transfer(pair.address, ethers.parseEther("2"));  // sell 5% tax

        // 读取 AfterHandled 事件，累计 burned
        const receipt = await (await ethers.provider.getTransactionReceipt((await ethers.provider.getBlock("latest"))!.hash)).logs;
        // 简化：在本地网络里，你也可以直接过滤 treasury 合约的事件来累计；下面写个更直白的读取：
        const iface = (await (await ethers.getContractFactory("SimpleTreasury")).interface);

        let burnedSum = 0n;
        for (const log of receipt) {
            if (log.address.toLowerCase() === (await treasury.getAddress()).toLowerCase()) {
                try {
                    const parsed = iface.parseLog({ topics: log.topics, data: log.data });
                    if (parsed?.name === "AfterHandled") {
                        burnedSum += parsed.args.burned as bigint;
                    }
                } catch { /* ignore non-matching */ }
            }
        }

        const ts1 = await token.totalSupply();
        expect(ts0 - ts1).to.eq(burnedSum);
    });
});
