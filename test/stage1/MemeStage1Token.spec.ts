import { expect } from "chai";
import { ethers } from "hardhat";

describe("MemeStage1Token", () => {
    it("1) 未开盘时：非owner转账应失败", async () => {
        const [owner, a, b] = await ethers.getSigners();

        const Token = await ethers.getContractFactory("MemeStage1Token");
        const t = await Token.deploy(ethers.parseEther("1000"));
        await t.waitForDeployment();

        // owner 给 a 一点币（允许，因为含 owner）
        await expect(t.connect(owner).transfer(a.address, ethers.parseEther("10"))).to.emit(t, "Transfer");

        // a -> b 此时未开盘，双方都不是 owner，应该失败
        await expect(t.connect(a).transfer(b.address, ethers.parseEther("1")))
            .to.be.revertedWith("trading not opened");
    });

    it("2) 开盘 + 反鲸鱼：从交易对买入超上限失败", async () => {
        const [owner, pair, buyer] = await ethers.getSigners();
        const Token = await ethers.getContractFactory("MemeStage1Token");
        const t = await Token.deploy(ethers.parseEther("1000000"));
        await t.waitForDeployment();

        // 开盘：设置交易对地址 & 限仓阈值
        await t.connect(owner).setUniswapV2Pair(pair.address);
        await t.connect(owner).setLimits(true, ethers.parseEther("10"), ethers.parseEther("100"));

        // ✅ 关键：给“交易对”地址先充足余额，避免下溢
        await t.connect(owner).transfer(pair.address, ethers.parseEther("200"));

        // 模拟“从交易对买入” => from==pair
        // 1) 买入到 50 枚，落在 [10,100]，应成功
        await expect(t.connect(pair).transfer(buyer.address, ethers.parseEther("50"))).to.emit(t, "Transfer");

        // 2) 再买入 100 枚，总持仓 150 > max(100)，应失败
        await expect(t.connect(pair).transfer(buyer.address, ethers.parseEther("100")))
            .to.be.revertedWith("holding out of range");
    });

    it("3) burn 能减少个人余额与 totalSupply", async () => {
        const [owner] = await ethers.getSigners();
        const Token = await ethers.getContractFactory("MemeStage1Token");
        const t = await Token.deploy(ethers.parseEther("1000"));
        await t.waitForDeployment();

        const ts0 = await t.totalSupply();
        const bal0 = await t.balanceOf(owner.address);

        await expect(t.connect(owner).burn(ethers.parseEther("10"))).to.emit(t, "Transfer");

        const ts1 = await t.totalSupply();
        const bal1 = await t.balanceOf(owner.address);

        expect(ts1).to.equal(ts0 - ethers.parseEther("10"));
        expect(bal1).to.equal(bal0 - ethers.parseEther("10"));
    });
});
