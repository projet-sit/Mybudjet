import { cp, mkdir } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const scriptDirectory = path.dirname(fileURLToPath(import.meta.url));
const source = path.resolve(scriptDirectory, '../dist');
const destination = path.resolve(scriptDirectory, '../../backend/src/admin-ui');

await mkdir(destination, { recursive: true });
await cp(source, destination, { recursive: true, force: true });
process.stdout.write(`Admin console copied to ${destination}\n`);
