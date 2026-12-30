import { createInterface } from 'node:readline';

// MCP stdio uses one JSON-RPC message per line; stdout is reserved for protocol messages.
export function serve({ tools, call, close }) {
  const active = new Map();
  let busy = false;
  let stopped = false;
  const input = createInterface({ input: process.stdin, crlfDelay: Infinity });
  const send = value => { if (!stopped) process.stdout.write(JSON.stringify(value) + '\n'); };
  const error = (id, code, message) => send({ jsonrpc: '2.0', id, error: { code, message } });
  const shutdown = () => {
    if (stopped) return;
    stopped = true;
    process.removeListener('SIGINT', onSignal);
    process.removeListener('SIGTERM', onSignal);
    for (const controller of active.values()) controller.abort();
    input.close();
    try { close?.(); } catch { /* Never expose cleanup errors. */ }
  };
  const onSignal = () => { shutdown(); process.exit(0); };
  process.once('SIGINT', onSignal);
  process.once('SIGTERM', onSignal);
  input.once('close', shutdown);

  input.on('line', async line => {
    let msg;
    try { msg = JSON.parse(line); } catch { error(null, -32700, 'Parse error'); return; }
    const object = value => value !== null && typeof value === 'object' && !Array.isArray(value);
    const hasId = object(msg) && Object.hasOwn(msg, 'id');
    const validId = !hasId || typeof msg.id === 'string' || (typeof msg.id === 'number' && Number.isFinite(msg.id));
    if (!object(msg) || msg.jsonrpc !== '2.0' || typeof msg.method !== 'string' || !validId || (msg.params !== undefined && !object(msg.params))) {
      error(hasId && validId ? msg.id : null, -32600, 'Invalid Request'); return;
    }
    if (!hasId) {
      if (msg.method === 'notifications/cancelled') active.get(msg.params?.requestId)?.abort();
      return;
    }
    const { id, method, params = {} } = msg;
    const result = value => send({ jsonrpc: '2.0', id, result: value });
    if (method === 'initialize') {
      const versions = ['2025-11-25', '2025-06-18', '2024-11-05'];
      if (typeof params.protocolVersion !== 'string' || !object(params.capabilities) || !object(params.clientInfo)) { error(id, -32602, 'Invalid params'); return; }
      result({ protocolVersion: versions.includes(params.protocolVersion) ? params.protocolVersion : versions[0], capabilities: { tools: {} }, serverInfo: { name: 'rabidora', version: '1.0.0' } });
    } else if (method === 'ping') result({});
    else if (method === 'tools/list') result({ tools });
    else if (method === 'tools/call') {
      if (typeof params.name !== 'string' || (params.arguments !== undefined && !object(params.arguments))) { error(id, -32602, 'Invalid params'); return; }
      if (!tools.some(tool => tool.name === params.name)) { error(id, -32602, 'Unknown tool'); return; }
      if (busy || active.has(id)) { error(id, -32600, '別の操作を実行中です。'); return; }
      busy = true;
      const controller = new AbortController();
      active.set(id, controller);
      try {
        const { value, images = [] } = await call(params.name, params.arguments ?? {}, controller.signal);
        if (!controller.signal.aborted) {
          result({ content: [
            { type: 'text', text: JSON.stringify(value) },
            ...images.map(data => ({ type: 'image', mimeType: 'image/png', data })),
          ] });
        }
      } catch (e) {
        if (!controller.signal.aborted) result({ content: [{ type: 'text', text: typeof e?.publicMessage === 'string' ? e.publicMessage : '操作に失敗しました。' }], isError: true });
      } finally { active.delete(id); busy = false; }
    } else error(id, -32601, 'Method not found');
  });
}
