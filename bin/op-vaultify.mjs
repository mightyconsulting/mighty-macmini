// op-vaultify.mjs: move ONE plaintext env file into this Mini's 1Password vault and turn it into pointers.
//
//   node ~/system/bin/op-vaultify.mjs <env-file> "<item title>" [--keep KEY,KEY] [--dry-run]
//
// --keep: keys that must stay literal in the file, e.g. a refresh token the consumer rotates and writes
// back on every use (QuickBooks). They stay out of 1Password so the writeback keeps working.
//
// ⛔ NEVER PRINTS A VALUE. Output: key NAMES, secret/literal classification, counts, ok/fail.
// Steps: (1) create (or reuse) item <title> in the vault this Mini's service account sees, one CONCEALED
// field per SECRET key; (2) verify every field by sha256 against the file; (3) rewrite the file in place:
// secret keys become `KEY=op://<vault>/<item>/<field>`, non-secret config (IDs, domains, environments) stays
// literal; (4) resolve the new file through op-env and confirm every key yields the original value
// (sha256). Any failure restores the original file. The original is never kept as a second copy.
import fs from 'node:fs';
import { parseEnv } from 'node:util';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';

const HOME = process.env.HOME;
const MARK = '# 1PASSWORD-POINTERS';
const args = process.argv.slice(2);
const KEEP = args.includes('--keep') ? args[args.indexOf('--keep') + 1].split(',') : [];
const [file, title] = args.filter((a, i) => !a.startsWith('--') && args[i - 1] !== '--keep');
const DRY = process.argv.includes('--dry-run');
if (!file || !title) { console.error('usage: op-vaultify.mjs <env-file> "<item title>" [--dry-run]'); process.exit(64); }

const OP = [`${HOME}/.local/bin/op`, '/opt/homebrew/bin/op'].find((p) => fs.existsSync(p));
const tok = parseEnv(fs.readFileSync(`${HOME}/.op/service-account.env`, 'utf8')).OP_SERVICE_ACCOUNT_TOKEN;
const op = (args, input) => execFileSync(OP, args, {
  env: { ...process.env, OP_SERVICE_ACCOUNT_TOKEN: tok }, encoding: 'utf8', input,
  stdio: [input ? 'pipe' : 'ignore', 'pipe', 'pipe'], maxBuffer: 64 << 20,
});
const sha = (v) => createHash('sha256').update(v ?? '').digest('hex');
const isSecret = (k) =>
  !/^NEXT_PUBLIC_/.test(k) && !/(_PATH|_PUBLIC_KEY|_SITE_KEY)$/.test(k) &&
  /(SECRET|TOKEN|PASSWORD|PASSWD|_KEY$|API_?KEY|PRIVATE|DATABASE_URL|DB_URL|CREDENTIAL|REFRESH|SIGNING|SALT|COOKIE)/i.test(k);

const original = fs.readFileSync(file, 'utf8');
if (original.startsWith(MARK)) { console.log(`already pointers: ${file}`); process.exit(0); }
const env = parseEnv(original);
const keys = Object.keys(env).filter((k) => env[k] !== '');
const secrets = keys.filter((k) => isSecret(k) && !KEEP.includes(k));
console.log(`${file}: ${keys.length} keys · ${secrets.length} secret → 1Password · ${keys.length - secrets.length} literal`);
console.log(`  secret:  ${secrets.join(' ')}`);
console.log(`  literal: ${keys.filter((k) => !secrets.includes(k)).join(' ')}`);
if (KEEP.length) console.log(`  kept literal on purpose (--keep): ${KEEP.join(' ')}`);
if (DRY) process.exit(0);

const vault = JSON.parse(op(['vault', 'list', '--format', 'json']))[0];
const existing = JSON.parse(op(['item', 'list', '--vault', vault.id, '--format', 'json']) || '[]').find((i) => i.title === title);
let id = existing?.id;
if (!id) {
  const item = { title, category: 'SECURE_NOTE', fields: [
    { id: 'notesPlain', type: 'STRING', purpose: 'NOTES', label: 'notesPlain',
      value: `From ${file.replace(HOME, '~')} (${new Date().toISOString().slice(0, 10)}, op-vaultify). That file now holds op:// pointers.` },
    ...secrets.map((k) => ({ id: k, type: 'CONCEALED', label: k, value: env[k] })) ] };
  id = JSON.parse(op(['item', 'create', '--vault', vault.id, '--format', 'json', '--template=/dev/stdin'], JSON.stringify(item))).id;
}
const got = JSON.parse(op(['item', 'get', id, '--vault', vault.id, '--format', 'json', '--reveal']));
const byLabel = new Map((got.fields || []).map((f) => [f.label, f]));
const bad = secrets.filter((k) => sha(byLabel.get(k)?.value) !== sha(env[k]));
if (bad.length) { console.error(`  ✗ vault copy differs for: ${bad.join(' ')}: file left unchanged`); process.exit(1); }
console.log(`  ✓ ${secrets.length} fields in "${vault.name}" › "${title}" verified by sha256`);

const header = `${MARK}: secret values live in 1Password ("${vault.name}" › "${title}").\n# Load with: op-env --env-file=<this file> -- <command>  (session shells and npm do this automatically)\n`;
const body = original.split('\n').map((line) => {
  const m = line.match(/^(\s*(?:export\s+)?)([A-Za-z_][A-Za-z0-9_]*)\s*=/);
  return m && secrets.includes(m[2]) ? `${m[1]}${m[2]}=op://${vault.id}/${id}/${byLabel.get(m[2]).id}` : line;
}).join('\n');
fs.writeFileSync(file, header + body, { mode: 0o600 });

try {
  const out = execFileSync(`${HOME}/system/bin/op-env`, [`--env-file=${file}`, '--', process.execPath, '-e',
    `const c=require('crypto');const o={};for(const k of ${JSON.stringify(keys)})o[k]=c.createHash('sha256').update(process.env[k]??'').digest('hex');console.log(JSON.stringify(o))`],
    { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
  const d = JSON.parse(out.trim().split('\n').pop());
  const wrong = keys.filter((k) => d[k] !== sha(env[k]));
  if (wrong.length) throw new Error(`resolved value differs for ${wrong.join(' ')}`);
  console.log(`  ✓ file now pointers; all ${keys.length} keys resolve to the original values`);
} catch (e) {
  fs.writeFileSync(file, original, { mode: 0o600 });
  console.error(`  ✗ ${String(e.message).split('\n')[0]}: original file restored`);
  process.exit(1);
}
