import { expect } from "chai";
import { ethers } from "hardhat";
import { loadFixture } from "@nomicfoundation/hardhat-network-helpers";
async function empty() {
  const [owner,bob] = await ethers.getSigners();
  const a = await ethers.deployContract("TestToken",["Token A","A"]);
  const b = await ethers.deployContract("TestToken",["Token B","B"]);
  const pool = await ethers.deployContract("MiniAMM",[await a.getAddress(),await b.getAddress()]);
  const p = await pool.getAddress();
  await a.approve(p,ethers.MaxUint256); await b.approve(p,ethers.MaxUint256);
  return {owner,bob,a,b,pool,p};
}
async function funded() {
  const f = await empty(); await f.pool.addLiquidity(1000000,4000000,0); return f;
}
describe("MiniAMM",()=>{
  for(const [x,y,z,out] of [[100,1000,1000,90],[1,1000,1000,0],[100000,1000000,4000000,362644],[1000,1000,1000,499]]) {
    it("quotes output "+x+"/"+y,async()=>{const {pool}=await loadFixture(empty);expect(await pool.getAmountOut(x,y,z)).to.equal(out);});
  }
  it("rejects invalid math",async()=>{const {pool}=await loadFixture(empty);await expect(pool.quote(0,1,1)).to.be.reverted;await expect(pool.getAmountOut(1,0,1)).to.be.reverted;});
  it("locks first shares",async()=>{const {pool,owner}=await loadFixture(funded);expect(await pool.balanceOf(owner.address)).to.equal(1999000);expect(await pool.balanceOf(await pool.DEAD())).to.equal(1000);});
  it("adds proportional liquidity",async()=>{const {pool}=await loadFixture(funded);await pool.addLiquidity(100000,400000,200000);expect(await pool.totalSupply()).to.equal(2200000);});
  it("uses only optimal B",async()=>{const {pool,b,owner}=await loadFixture(funded);const before=await b.balanceOf(owner.address);await pool.addLiquidity(100000,900000,0);expect(before-await b.balanceOf(owner.address)).to.equal(400000);});
  it("uses only optimal A",async()=>{const {pool,a,owner}=await loadFixture(funded);const before=await a.balanceOf(owner.address);await pool.addLiquidity(900000,400000,0);expect(before-await a.balanceOf(owner.address)).to.equal(100000);});
  it("rejects excessive minimum shares",async()=>{const {pool}=await loadFixture(funded);await expect(pool.addLiquidity(100000,400000,200001)).to.be.reverted;});
  it("removes proportional liquidity",async()=>{const {pool}=await loadFixture(funded);await pool.removeLiquidity(100000,50000,200000);expect(await pool.reserveA()).to.equal(950000);expect(await pool.reserveB()).to.equal(3800000);});
  it("last provider cannot remove locked liquidity",async()=>{const {pool,owner}=await loadFixture(funded);await pool.removeLiquidity(await pool.balanceOf(owner.address),0,0);expect(await pool.totalSupply()).to.equal(1000);expect(await pool.reserveA()).to.equal(500);expect(await pool.reserveB()).to.equal(2000);});
  it("swaps A for B",async()=>{const {pool,a,b,bob}=await loadFixture(funded);await pool.swap(await a.getAddress(),100000,362644,bob.address);expect(await b.balanceOf(bob.address)).to.equal(362644);});
  it("swaps B for A",async()=>{const {pool,a,b,bob}=await loadFixture(funded);const out=await pool.getAmountOut(100000,4000000,1000000);await pool.swap(await b.getAddress(),100000,out,bob.address);expect(await a.balanceOf(bob.address)).to.equal(out);});
  it("rejects slippage",async()=>{const {pool,a,owner}=await loadFixture(funded);await expect(pool.swap(await a.getAddress(),100000,362645,owner.address)).to.be.reverted;expect(await pool.reserveA()).to.equal(1000000);});
  it("rejects missing allowance",async()=>{const {pool,a,bob}=await loadFixture(funded);await expect(pool.connect(bob).swap(await a.getAddress(),100,0,bob.address)).to.be.reverted;expect(await pool.reserveA()).to.equal(1000000);});
  it("donations do not alter reserves; skim returns excess",async()=>{const {pool,a,p,bob}=await loadFixture(funded);await a.transfer(p,100);expect(await pool.reserveA()).to.equal(1000000);await pool.skim(bob.address);expect(await a.balanceOf(bob.address)).to.equal(100);expect(await pool.reserveA()).to.equal(1000000);});
  it("sync adopts donations",async()=>{const {pool,b,p}=await loadFixture(funded);await b.transfer(p,123);await pool.sync();expect(await pool.reserveB()).to.equal(4000123);});
  it("inverse quote",async()=>{const {pool}=await loadFixture(empty);expect(await pool.getAmountIn(90,1000,1000)).to.equal(100);});
  it("randomized swaps preserve k and match reference",async()=>{const {pool,a,b,owner}=await loadFixture(funded);let seed=42;for(let i=0;i<40;i++){seed=(Math.imul(seed,1664525)+1013904223)>>>0;const x=BigInt(seed%10000+100);const ra=await pool.reserveA(),rb=await pool.reserveB();const forward=i%2===0;const rin=forward?ra:rb,rout=forward?rb:ra;const out=x*997n*rout/(rin*1000n+x*997n);await pool.swap(await (forward?a:b).getAddress(),x,out,owner.address);expect(await pool.reserveA()).to.equal(forward?ra+x:ra-out);expect(await pool.reserveB()).to.equal(forward?rb-out:rb+x);expect((await pool.reserveA())*(await pool.reserveB())>=ra*rb).to.equal(true);}});
  it("fuzz output always below reserve",async()=>{const {pool}=await loadFixture(empty);let seed=123;for(let i=0;i<100;i++){seed=(Math.imul(seed,1664525)+1013904223)>>>0;const x=BigInt(seed)+1n;const y=BigInt(seed%10000+1);const z=BigInt(seed%99999+1);expect(await pool.getAmountOut(x,y,z)<z).to.equal(true);}});
});
