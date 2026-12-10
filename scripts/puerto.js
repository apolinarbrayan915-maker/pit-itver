'use strict';
// Uso: node scripts/puerto.js <puerto | bd>  → código 0 si hay algo escuchando, 1 si no.
//   bd: usa el puerto de PostgreSQL escrito en DATABASE_URL del archivo .env (5432 si no hay .env).
// Lo usan INSTALAR.bat e INICIAR.bat para revisar PostgreSQL y la plataforma (3000).
const fs = require('fs');
const path = require('path');
const net = require('net');

let puerto = Number(process.argv[2]);
if (process.argv[2] === 'bd') {
  puerto = 5432;
  try {
    const env = fs.readFileSync(path.join(__dirname, '..', '.env'), 'utf8');
    const url = /^DATABASE_URL=(.+)$/m.exec(env);
    if (url) puerto = Number(new URL(url[1].trim()).port) || 5432;
  } catch { /* sin .env: se queda 5432 */ }
}
if (process.argv[2] === 'app') {
  puerto = 3000;
  try {
    const env = fs.readFileSync(path.join(__dirname, '..', '.env'), 'utf8');
    puerto = Number((/^PORT=(\d+)/m.exec(env) || [])[1]) || 3000;
  } catch { /* sin .env */ }
}
const s = net.connect({ port: puerto, host: 'localhost', timeout: 2000 });
s.on('connect', () => { s.end(); process.exit(0); });
s.on('timeout', () => process.exit(1));
s.on('error', () => process.exit(1));
