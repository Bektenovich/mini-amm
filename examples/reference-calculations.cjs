const assert = require('node:assert/strict');
function quote(x,y,d) { return d*997n*y/(x*1000n+d*997n); }
const x=1000000n,y=1000000n;
assert.equal(quote(x,y,1000n),996n);
for(const d of [1000n,10000n,100000n,500000n]) {
  const q=quote(x,y,d);
  assert(q<y);
  assert((x+d)*(y-q)>=x*y);
}
console.log('Reference AMM calculations passed');
