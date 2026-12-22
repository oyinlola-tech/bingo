import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

for (const kind of ['verify','reset']) {
  test(kind + ' email uses an in-app code', async () => {
    const html = await readFile(new URL('../emails/generated/' + kind + '.html',import.meta.url),'utf8');
    assert.ok(html.includes('{{ .Token }}'));
    assert.ok(html.includes('{{ .SiteURL }}'));
    assert.ok(!html.includes('.ConfirmationURL'));
    assert.ok(!html.includes('.TokenHash'));
  });
}
