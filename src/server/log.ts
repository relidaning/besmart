import { appendFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const directory = fileURLToPath(new URL('../../logs/', import.meta.url));

export function logEvent(event: string, error?: unknown) {
  const time = new Date().toISOString();
  const level = error === undefined ? 'INFO' : 'ERROR';
  const detail = error instanceof Error ? ' ' + error.name : '';
  try {
    mkdirSync(directory, { recursive: true });
    appendFileSync(directory + time.slice(0, 10) + '.log', time + ' ' + level + ' ' + event + detail + '\n');
  } catch (err) {
    console.error('Cannot write application log', err);
  }
}
