import fs from 'fs';
import pg from 'pg';

function splitSql(text) {
  const stmts = [];
  let i = 0;
  let buf = '';
  while (i < text.length) {
    if (text.startsWith('--', i)) {
      const end = text.indexOf('\n', i);
      buf += text.slice(i, end === -1 ? text.length : end + 1);
      i = end === -1 ? text.length : end + 1;
      continue;
    }
    if (text[i] === "'") {
      buf += text[i++];
      while (i < text.length) {
        buf += text[i];
        if (text[i] === "'" && text[i + 1] === "'") {
          buf += text[++i];
          i++;
          continue;
        }
        if (text[i] === "'") {
          i++;
          break;
        }
        i++;
      }
      continue;
    }
    if (text[i] === '$') {
      const m = text.slice(i).match(/^\$([A-Za-z0-9_]*)\$/);
      if (m) {
        const tag = m[0];
        buf += tag;
        i += tag.length;
        const end = text.indexOf(tag, i);
        if (end === -1) throw new Error('Unclosed dollar quote');
        buf += text.slice(i, end + tag.length);
        i = end + tag.length;
        continue;
      }
    }
    if (text[i] === ';') {
      const stmt = buf.trim();
      if (stmt) stmts.push(stmt);
      buf = '';
      i++;
      continue;
    }
    buf += text[i++];
  }
  const tail = buf.trim();
  if (tail) stmts.push(tail);
  return stmts;
}

const url = process.env.DATABASE_URL;
if (!url) {
  console.error('DATABASE_URL required');
  process.exit(1);
}

const client = new pg.Client({ connectionString: url, ssl: { rejectUnauthorized: false } });
await client.connect();

const files = [
  'neon/migrations/001_initial_schema.sql',
  'neon/migrations/002_rls_units_tenant_rpc.sql',
];

try {
  for (const file of files) {
    const text = fs.readFileSync(file, 'utf8');
    const stmts = splitSql(text);
    console.log(`Applying ${file} (${stmts.length} statements)...`);
    for (let n = 0; n < stmts.length; n++) {
      try {
        await client.query(stmts[n]);
      } catch (e) {
        console.error(`FAIL ${file} #${n + 1}:`, e.message);
        console.error(stmts[n].slice(0, 300));
        process.exit(1);
      }
    }
    console.log(`OK ${file}`);
  }
} finally {
  await client.end();
}
