'use strict';
// Render settings: only overrides; everything else comes from config-example.js
exports.port = Number(process.env.PORT) || 8000;
exports.bindaddress = '0.0.0.0';
// Run everything in one process so it fits in Render's free 512 MB
exports.subprocesses = 0;
// The game screen is hosted on this domain, so Showdown's login server can't vouch for names.
// Let players pick any unregistered name without a password.
exports.noguestsecurity = true;
