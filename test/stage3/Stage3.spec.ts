import { expect } from "chai";
import { ethers, upgrades } from "hardhat";
import type {
    Stage3Token, Stage3Token__factory,
    TriBandTax, TriBandTax__factory,
    SimpleTreasury, SimpleTreasury__factory
} from "../../typechain-types";

describe("Stage3: 三档税率 + 国库拆分", () => {
    it("买卖转三档税 + 国库拆分(10%烧/20%营销/70%留存)", async () => {
        const [deployer, marketing, user, pair] = await ethers.getSigners();

        // 1) 部署主币(UUPS)
        const T: Stage3Token__factory = await ethers.getContractFactory("Stage3Token") as any;
        const token = (await upgrades.deployProxy(T, ["MemeStage3", "MS3", ethers.parseEther("1000")], { kind: "uups" })) as unknown as Stage3Token;
        await token.waitForDeployment();

        // 2) 部署国库 & 税策略
        const TreasuryF: SimpleTreasury__factory = await ethers.getContractFactory("SimpleTreasury") as any;
        const treasury = (await TreasuryF.deploy(marketing.address, 1000, 2000)) as unknown as SimpleTreasury; // 10% burn, 20% mkt
        await treasury.waitForDeployment();

        const TaxF: TriBandTax__factory = await ethers.getContractFactory("TriBandTax") as any;
        const tax = (await TaxF.deploy(pair.address, 300, 500, 0)) as unknown as TriBandTax; // buy3/sell5/transfer0
        await tax.waitForDeployment();

        // 3) 绑定
        await token.setUniswapV2Pair(pair.address);
        await token.setTreasuryHandler(await treasury.getAddress());
        await token.setTaxHandler(await tax.getAddress());

        // 给“交易对地址”备货，否则 pair→user 会下溢
        await tax.setExempt(deployer.address, true); // ✅ 备货不收税
        await token.transfer(pair.address, ethers.parseEther("500"));

        // === Buy: pair -> user 100, 税=3，净=97 ===
        const user0 = await token.balanceOf(user.address); // 0
        const fee0 = await token.balanceOf(await treasury.getAddress()); // 0
        const ts0 = await token.totalSupply(); // 1000

        await expect(token.connect(pair).transfer(user.address, ethers.parseEther("100"))).to.emit(token, "Transfer");

        const user1 = await token.balanceOf(user.address); // 97
        const fee1 = await token.balanceOf(await treasury.getAddress()); // 2.1
        const ts1 = await token.totalSupply(); // 1000

        expect(user1 - user0).to.eq(ethers.parseEther("97"));  // 到账 97
        // 正确写法：期望国库余额 + 税的 70% = 2.1
        const TAX_BUY = ethers.parseEther("3");     // 100 * 3%
        const RETAIN_70 = (TAX_BUY * 70n) / 100n;   // 2.1
        expect(fee1 - fee0).to.eq(RETAIN_70);

        // after-hook: 3 的 10% = 0.3 被 burn, 20% = 0.6 给营销, 70% = 2.1 留库
        const mkt1 = await token.balanceOf(marketing.address);  // 0.6
        expect(mkt1).to.eq(ethers.parseEther("0.6"));
        expect(ts1).to.eq(ts0 - ethers.parseEther("0.3"));     // 总量减少 0.3（真正销毁）

        // === Sell: user -> pair 100, 税=5，净=95 ===
        // ✅ 补仓 3 个，确保用户余额 ≥ 100
        await token.transfer(user.address, ethers.parseEther("3"));
        await token.connect(user).transfer(pair.address, ethers.parseEther("100"));
        
        const mkt2 = await token.balanceOf(marketing.address);
        const fee2 = await token.balanceOf(await treasury.getAddress());
        const ts2 = await token.totalSupply();

        // 本次税=5：营销新增 1.0，总量再减 0.5，国库余额+ 3.5
        expect(mkt2 - mkt1).to.eq(ethers.parseEther("1.0"));
        expect(ts2).to.eq(ts1 - ethers.parseEther("0.5"));
        expect(fee2 - fee1).to.eq(ethers.parseEther("3.5"));

        // === Transfer: deployer -> user 50, 税=0 ===
        const user2 = await token.balanceOf(user.address);
        await token.transfer(user.address, ethers.parseEther("50"));
        const user3 = await token.balanceOf(user.address);
        expect(user3 - user2).to.eq(ethers.parseEther("50"));
    });

    it("白名单豁免：exempt 后不收税", async () => {
        const [deployer, marketing, alice, pair] = await ethers.getSigners();

        const T: Stage3Token__factory = await ethers.getContractFactory("Stage3Token") as any;
        const token = (await upgrades.deployProxy(T, ["MemeStage3", "MS3", ethers.parseEther("1000")], { kind: "uups" })) as unknown as Stage3Token;
        await token.waitForDeployment();

        const TreasuryF: SimpleTreasury__factory = await ethers.getContractFactory("SimpleTreasury") as any;
        const treasury = (await TreasuryF.deploy(marketing.address, 1000, 2000)) as unknown as SimpleTreasury;
        await treasury.waitForDeployment();

        const TaxF: TriBandTax__factory = await ethers.getContractFactory("TriBandTax") as any;
        const tax = (await TaxF.deploy(pair.address, 300, 500, 0)) as unknown as TriBandTax;
        await tax.waitForDeployment();

        await token.setUniswapV2Pair(pair.address);
        await token.setTreasuryHandler(await treasury.getAddress());
        await token.setTaxHandler(await tax.getAddress());

        await token.transfer(pair.address, ethers.parseEther("100")); // 备货
        await tax.setExempt(alice.address, true);                     // 豁免

        const u0 = await token.balanceOf(alice.address);
        await token.connect(pair).transfer(alice.address, ethers.parseEther("10")); // buy but exempt

        const u1 = await token.balanceOf(alice.address);
        expect(u1 - u0).to.eq(ethers.parseEther("10")); // 没扣税
    });
});
