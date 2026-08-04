import fs from 'fs';

const file = process.argv[2];
const text = fs.readFileSync(file, 'utf8');
const stmts = [];
let buf = '';
for (const line of text.split('\n')) {
  const t = line.trim();
  buf += `${line}\n`;
  if (t.endsWith(';')) {
    const stmt = buf.trim().replace(/;$/, '');
    if (stmt.replace(/^\s*--.*$/gm, '').trim()) stmts.push(stmt);
    buf = '';
  }
}
if (buf.trim()) stmts.push(buf.trim().replace(/;$/, ''));

if (process.argv.includes('--heads')) {
  console.log(
    JSON.stringify(
      stmts.map((s, i) => ({
        i,
        head: s.slice(0, 80).replace(/\n/g, ' '),
        len: s.length,
      })),
      null,
      2,
    ),
  );
} else {
  console.log(JSON.stringify(stmts));
}
