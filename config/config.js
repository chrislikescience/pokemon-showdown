'use strict';
// Render settings: only overrides; everything else comes from config-example.js
const fs = require('fs');
const path = require('path');
const https = require('https');

exports.port = Number(process.env.PORT) || 8000;
exports.bindaddress = '0.0.0.0';
// Run everything in one process so it fits in Render's free 512 MB
exports.subprocesses = 0;
// The game screen is hosted on this domain, so Showdown's login server can't vouch for names.
// Let players pick any unregistered name without a password.
exports.noguestsecurity = true;

const STATIC_DIR = path.join(__dirname, '..', 'server', 'static');
const INDEX_PATH = path.join(STATIC_DIR, 'index.html');
const PAGE_URL = /^\/(?:[A-Za-z0-9][A-Za-z0-9-]*\/?|index\.html)?$/;
// Files we don't host ourselves (mainly Pokemon sprites) are fetched from Showdown by this server,
// so visitors' browsers only ever talk to this domain (needed on school / managed Chromebooks).
const PROXY_PREFIXES = ['/sprites/', '/fx/', '/data/', '/js/', '/config/', '/style/'];

function proxyToShowdown(req, res) {
	const upstream = https.get('https://play.pokemonshowdown.com' + req.url, {
		headers: {'User-Agent': 'Mozilla/5.0 (PBattler proxy)', 'Accept-Encoding': 'identity'},
		timeout: 15000,
	}, up => {
		const status = up.statusCode || 502;
		if (status >= 300 && status < 400) {
			up.resume();
			res.writeHead(404);
			res.end();
			return;
		}
		const headers = {
			'Content-Type': up.headers['content-type'] || 'application/octet-stream',
			'Cache-Control': status === 200 ? 'public, max-age=604800' : 'no-cache',
		};
		if (up.headers['content-length']) headers['Content-Length'] = up.headers['content-length'];
		res.writeHead(status, headers);
		up.pipe(res);
	});
	upstream.on('timeout', () => upstream.destroy(new Error('timeout')));
	upstream.on('error', () => {
		if (!res.headersSent) res.writeHead(502);
		res.end();
	});
}

exports.customhttpresponse = function (req, res) {
	if (req.method !== 'GET' && req.method !== 'HEAD') return false;
	const url = (req.url || '/').split('?')[0];

	// Always serve the main page fresh (no browser caching), so updates show up immediately.
	if (PAGE_URL.test(url)) {
		try {
			const html = fs.readFileSync(INDEX_PATH);
			res.writeHead(200, {'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-cache'});
			res.end(html);
			return true;
		} catch (e) {
			return false;
		}
	}

	if (PROXY_PREFIXES.some(prefix => url.startsWith(prefix))) {
		let localPath;
		try {
			localPath = path.join(STATIC_DIR, decodeURIComponent(url));
		} catch (e) {
			return false;
		}
		if (!localPath.startsWith(STATIC_DIR + path.sep) || url.includes('..')) return false;
		if (fs.existsSync(localPath)) return false; // we host it ourselves
		proxyToShowdown(req, res);
		return true;
	}
	return false;
};
