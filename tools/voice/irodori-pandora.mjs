import { createServer } from 'node:http';
import { access, mkdtemp, readFile, rmdir, unlink } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

// Adapt the workstation's existing ProjectPandora voices to the speech endpoint used by the game.
const [project, owner] = process.argv.slice(2);
if (!project || (owner && !/^[1-9][0-9]*$/.test(owner))) {
  console.error('Usage: node tools/voice/irodori-pandora.mjs <ProjectPandora directory>');
  process.exit(2);
}

const root = resolve(project);
const adapter = join(root, '03_配信システム', 'reaction-lab', 'voice', 'main.mjs');
const python = join(root, '.local', 'irodori-tts', 'repo', '.venv', 'Scripts', 'python.exe');
await Promise.all([access(adapter), access(python)]);
const { synthesize, closeVoice } = await import(pathToFileURL(adapter));
const scratch = await mkdtemp(join(tmpdir(), 'rabidora-irodori-'));
const port = owner ? Number(process.argv[4] ?? 47889) : 8088;
if (owner && (!Number.isInteger(port) || port<42000 || port>47999)) throw Error('Invalid game port');
const host = '127.0.0.1';

let busy = false;
let counter = 0;
let current;

function json(response, code, body) {
  if (response.destroyed || response.headersSent) return;
  response.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8' });
  response.end(JSON.stringify(body));
}

async function readRequest(request) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > 4096) throw new Error('Request too large');
    chunks.push(chunk);
  }
  return JSON.parse(Buffer.concat(chunks).toString('utf8'));
}

const server = createServer(async (request, response) => {
  if (request.headers.host !== `${host}:${port}` || request.headers.origin) {
    return json(response, 403, { error: 'Local application requests only' });
  }
  if (request.method === 'GET' && request.url === '/health') {
    return json(response, 200, { status: 'ready', model: 'irodori-tts', busy });
  }
  if (request.method !== 'POST' || request.url !== '/v1/audio/speech') {
    return json(response, 404, { error: 'Unknown endpoint' });
  }
  if (busy) return json(response, 503, { error: 'Synthesizer busy' });
  if (!request.headers['content-type']?.toLowerCase().startsWith('application/json')) {
    return json(response, 415, { error: 'Expected application/json' });
  }
  let payload;
  try {
    payload = await readRequest(request);
    if (payload?.model !== 'irodori-tts' || payload.response_format !== 'wav' ||
        !['luna', 'athena'].includes(payload.voice) ||
        typeof payload.input !== 'string' || !payload.input.trim() || [...payload.input].length > 120) {
      throw new Error('Invalid speech request');
    }
  } catch {
    return json(response, 400, { error: 'Expected Japanese speech text and voice luna or athena' });
  }
  if (busy) return json(response, 503, { error: 'Synthesizer busy' });
  if (response.destroyed) return;

  busy = true;
  const path = join(scratch, `utterance-${++counter}.wav`);
  const abort = new AbortController();
  current = abort;
  response.once('close', () => {
    if (!response.writableEnded) abort.abort();
  });
  try {
    await synthesize({ speaker: payload.voice, text: payload.input, path, steps: 20, signal: abort.signal });
    const audio = await readFile(path);
    if (!response.destroyed) {
      response.writeHead(200, { 'Content-Type': 'audio/wav', 'Content-Length': audio.length });
      response.end(audio);
    }
  } catch {
    json(response, 503, { error: 'ProjectPandora synthesis unavailable' });
  } finally {
    await unlink(path).catch(() => {});
    current = undefined;
    busy = false;
  }
});

server.headersTimeout = 10000;
server.requestTimeout = 10000;

// An in-game launch belongs to that process, including forced exits.
const watcher = owner && setInterval(() => {
  try { process.kill(Number(owner), 0); } catch { void shutdown(); }
}, 2000);
let stopping = false;
async function shutdown() {
  if (stopping) return;
  stopping = true;
  if (watcher) clearInterval(watcher);
  current?.abort();
  server.close();
  server.closeAllConnections();
  await closeVoice();
  await rmdir(scratch).catch(() => {});
}

server.on('error', async (error) => {
  console.error(`Irodori bridge could not start: ${error.code ?? error.name}`);
  await shutdown();
  process.exitCode = 1;
});
process.once('SIGINT', shutdown);
process.once('SIGTERM', shutdown);
server.listen(port, host, () => console.log(`Irodori bridge ready: http://${host}:${port}`));
