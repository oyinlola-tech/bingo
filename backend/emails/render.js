import React from 'react';
import { render } from '@react-email/render';
import { writeFile, mkdir } from 'node:fs/promises';
import { Message } from './message.js';
await mkdir('emails/generated', { recursive: true });
for (const kind of ['verify', 'reset']) {
  const html = await render(React.createElement(Message, {
    kind, code: '{{ .Token }}', url: '{{ .SiteURL }}', assetBase: '{{ .SiteURL }}'
  }));
  await writeFile('emails/generated/' + kind + '.html', html);
}
