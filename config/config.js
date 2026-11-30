'use strict';
// Render settings: only overrides; everything else comes from config-example.js
const fs = require('fs');
const path = require('path');

exports.port = Number(process.env.PORT) || 8000;
exports.bindaddress = '0.0.0.0';
// Run everything in one process so it fits in Render's free 512 MB
exports.subprocesses = 0;
// The game screen is hosted on this domain, so Showdown's login server can't vouch for names.
// Let players pick any unregistered name without a password.
exports.noguestsecurity = true;

// Always serve the main page fresh (no browser caching), so updates show up immediately.
const INDEX_PATH = path.join(__dirname, '..', 'server', 'static', 'index.html');
const PAGE_URL = /^\/(?:[A-Za-z0-9][A-Za-z0-9-]*\/?|index\.html)?$/;
exports.customhttpresponse = function (req, res) {
	const url = (req.url || '/').split('?')[0];
	if (!PAGE_URL.test(url)) return false;
	try {
		const html = fs.readFileSync(INDEX_PATH);
		res.writeHead(200, {'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-cache'});
		res.end(html);
		return true;
	} catch (e) {
		return false;
	}
};
