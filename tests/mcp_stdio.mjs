import { spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import assert from 'node:assert/strict';
import { once } from 'node:events';

const script = `import { serve } from './tools/mcp/stdio.mjs';
serve({ tools: [{ name: 'test', inputSchema: { type: 'object' } }],
 call: async (name, args, signal) => {
   if (args.wait) await new Promise(resolve => signal.addEventListener('abort', resolve, { once: true }));
   if (args.secret) throw new Error('secret');
   if (args.public) throw Object.assign(new Error('secret'), { publicMessage: '公開エラー' });
   return { value: { ok: true, args }, images: args.images ? ['iVBORw0KGgo=', 'iVBORw0KGgoAAA=='] : [] };
 }, close: () => {} });`;
const child = spawn(process.execPath, ['--input-type=module', '-e', script], { stdio: ['pipe', 'pipe', 'pipe'] });
const lines = createInterface({ input: child.stdout });
const pending = [];
lines.on('line', line => pending.shift()?.(JSON.parse(line)));
const receive = () => new Promise(resolve => pending.push(resolve));
const send = message => child.stdin.write(typeof message === 'string' ? message + '\n' : JSON.stringify(message) + '\n');
const request = async (id, method, params) => { const response = receive(); send({ jsonrpc: '2.0', id, method, params }); return response; };
try {
  assert.equal((await request(1, 'initialize', { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'test', version: '1' } })).result.serverInfo.name, 'rabidora');
  assert.equal((await request(2, 'tools/list')).result.tools[0].name, 'test');
  assert.deepEqual(JSON.parse((await request(3, 'tools/call', { name: 'test', arguments: { x: 1 } })).result.content[0].text), { ok: true, args: { x: 1 } });
  assert.equal((await request(4, 'tools/call', { name: 'test', arguments: { secret: true } })).result.content[0].text, '操作に失敗しました。');
  assert.equal((await request(5, 'tools/call', { name: 'test', arguments: { public: true } })).result.content[0].text, '公開エラー');
  send({ jsonrpc: '2.0', id: 6, method: 'tools/call', params: { name: 'test', arguments: { wait: true } } });
  assert.equal((await request(7, 'tools/call', { name: 'test' })).error.code, -32600);
  send({ jsonrpc: '2.0', method: 'notifications/cancelled', params: { requestId: 6 } });
  assert.equal((await request(8, 'ping')).id, 8);
  assert.equal((await request(9, 'resources/list')).error.code, -32601);
  const images = (await request(10, 'tools/call', { name: 'test', arguments: { images: true } })).result.content;
  assert.deepEqual(JSON.parse(images[0].text), { ok: true, args: { images: true } });
  assert.deepEqual(images.slice(1), [
    { type: 'image', mimeType: 'image/png', data: 'iVBORw0KGgo=' },
    { type: 'image', mimeType: 'image/png', data: 'iVBORw0KGgoAAA==' },
  ]);
  const bad = receive(); send('{'); assert.equal((await bad).error.code, -32700);
  child.stdin.end();
  const [code] = await once(child, 'exit');
  assert.equal(code, 0);
  console.log('MCP stdio tests passed');
} finally { child.kill(); }
