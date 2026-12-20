import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';

const run = promisify(execFile);
const checker = fileURLToPath(new URL('./watch-session.ps1', import.meta.url));

// Run only on loss of the original connection. The normal watch loop has no
// extra PowerShell process, network poll, or background timer.
async function checkSession({ port, browserId }) {
  if (process.platform !== 'win32') return 'changed';
  const shell = path.join(process.env.SystemRoot, 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');
  const { stdout } = await run(shell, [
    '-NoLogo', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'RemoteSigned', '-File', checker,
    '-WatcherId', String(process.pid), '-WatchPort', String(port), '-WatchBrowserId', browserId,
  ], { windowsHide: true, timeout: 9000, maxBuffer: 16384 });
  return stdout.trim();
}

export async function recoverWatch(options, connect, stopping, check = checkSession, wait = delay) {
  const deadline = Date.now() + 45000;
  for (const backoff of [0, 800, 1800, 3500, 6500, 10000]) {
    if (stopping() || Date.now() + backoff > deadline) break;
    if (backoff) await wait(backoff);
    if (stopping() || Date.now() > deadline) break;
    let candidate;
    try {
      const verdict = await check(options);
      if (stopping()) break;
      if (verdict === 'waiting') continue;
      if (verdict !== 'verified') return { reason: verdict === 'ended' ? 'ended' : 'changed' };
      // The existing connector validates the original browser ID again.
      candidate = await connect(options.port, options.browserId);
      const confirmed = await check(options);
      if (confirmed === 'verified' && !candidate.closed && !stopping()) {
        return { anchor: candidate, reason: 'restored' };
      }
      candidate.close();
      if (confirmed !== 'waiting' && confirmed !== 'verified') return { reason: 'changed' };
    } catch (error) {
      candidate?.close();
      if (error?.name === 'CdpIdentityMismatchError') return { reason: 'changed' };
      // Machine wake-up can briefly delay both the OS check and the local socket.
    }
  }
  return { reason: stopping() ? 'stopped' : 'unavailable' };
}
