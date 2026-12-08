'use strict';
// Uso: node scripts/puerto.js <puerto>  → código 0 si hay algo escuchando en ese puerto, 1 si no.
// Lo usan INSTALAR.bat e INICIAR.bat para revisar PostgreSQL (5432) y la plataforma (3000).
const net = require('net');
const puerto = Number(process.argv[2]);
const s = net.connect({ port: puerto, host: 'localhost', timeout: 2000 });
s.on('connect', () => { s.end(); process.exit(0); });
s.on('timeout', () => process.exit(1));
s.on('error', () => process.exit(1));
