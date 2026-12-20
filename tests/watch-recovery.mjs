import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { pathToFileURL, fileURLToPath } from 'node:url';

const root = process.argv[2] || fileURLToPath(new URL('../engine/',import.meta.url));
const { recoverWatch } = await import(pathToFileURL(path.resolve(root,'scripts/watch-recovery.mjs')));
const opts = {port: 9335, browserId: 'original'};
const noWait = async () => {};
let attempts = 0, closed = 0;
const connect = async (port, browserId) => {
  assert.equal(port, opts.port);
  assert.equal(browserId, opts.browserId);
  attempts++;
  return { close(){ closed++; } };
};
const run = (statuses, fn=connect) => recoverWatch(opts,fn,()=>false,async()=>statuses.shift() ?? 'waiting',noWait);
assert.equal((await run(['waiting','waiting','verified','verified'])).reason,'restored');
assert.equal(attempts,1);
assert.equal((await run(['changed'])).reason,'changed');
assert.equal((await run(['ended'])).reason,'ended');
assert.equal((await run([])).reason,'unavailable');
assert.equal(attempts,1);
assert.equal((await run(['verified','changed'])).reason,'changed');
assert.equal(closed,1);
assert.equal((await run(['verified','verified','verified'],async (...args)=>{
  if (attempts++===2) throw new Error('temporary timeout');
  return connect(...args);
})).reason,'restored');
assert.equal((await run(['verified'],async()=>{throw Object.assign(new Error(),{name:'CdpIdentityMismatchError'});})).reason,'changed');
assert.equal((await recoverWatch(opts,connect,()=>true,()=>assert.fail(),noWait)).reason,'stopped');
const controls = {};
const context=vm.createContext({$:id=>controls[id]??={}, icons(){}, launchBusy:false});
vm.runInContext(readFileSync(path.resolve(root,'hub/connection.js'),'utf8'),context);
for (const [status,label,disabled,banner] of [
  ['recovering','正在恢复连接…',true,false],
  ['repairable','恢复换肤服务',false,false],
  ['connected','打开桌面 ChatGPT',false,false],
  ['unconnected','打开并连接桌面端',false,true],
  ['closed','打开并连接桌面端',false,false],
]) {
  context.status=status;
  vm.runInContext('AriaConnection.render({status})',context);
  assert.equal(controls.desktopConnectLabel.textContent,label);
  assert.equal(controls.desktopConnect.disabled,disabled);
  assert.equal(!controls.connectionBanner.hidden,banner);
}
const { syncVideoAudio } = await import(pathToFileURL(path.resolve(root,'scripts/injector.mjs')));
const page = vm.createContext({
  window:{}, document:{hidden:false,readyState:'complete',querySelector:()=>({})},
  location:{protocol:'app:',pathname:'/',search:''}, URLSearchParams,
});
const target = {evaluate:async code=>vm.runInContext(code,page)};
let repairs=0;
const checkPage = (revision='latest') => syncVideoAudio([target],false,revision,async verified=>{
  assert.equal(verified,target);
  repairs++;
  page.window.__CODEX_DREAM_SKIN_STATE__={revision:'latest'};
});
await checkPage(null);
page.document.hidden=true;
await checkPage();
page.document.hidden=false;
page.window.__CODEX_DREAM_SKIN_DISABLED__=true;
await checkPage();
page.window.__CODEX_DREAM_SKIN_DISABLED__=false;
page.location.protocol='https:';
await checkPage();
assert.equal(repairs,0);
page.location.protocol='app:';
await checkPage();
await checkPage();
assert.equal(repairs,1);
page.window.__CODEX_DREAM_SKIN_STATE__={revision:'old'};
await checkPage();
assert.equal(repairs,2);
await checkPage();
page.location.search='?initialRoute=/avatar-overlay';
delete page.window.__CODEX_DREAM_SKIN_STATE__;
await checkPage();
assert.equal(repairs,2);
console.log('watch-recovery: retry, cancellation, desktop identity, sidebar and renderer recovery passed');
