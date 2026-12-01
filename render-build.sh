#!/usr/bin/env bash
# Render build for PBattler: builds the server, hides Gen 8-9, and hosts the game screen on this domain.
set -e

# 1. Hide Gen 8, Gen 9 and Champions formats, anything built on them, and any section left empty
#    (PBattler's own formats live in config/custom-formats.ts and are not affected)
if ! grep -q "pbattler-gen-filter" config/formats.ts; then
cat >> config/formats.ts <<'EOF'

// pbattler-gen-filter: hide Gen 8, Gen 9 and Champions formats
{
	const NEW_GEN_NAME = /^\[(Gen [89]|Champions)\]/i;
	const NEW_GEN_RULE = /\[(Gen [89]|Champions)\]/i;
	const isNewGen = (f: any) =>
		(f.name && NEW_GEN_NAME.test(f.name)) || (f.mod && /^(gen[89]|champions)/i.test(f.mod));
	const usesNewGen = (f: any) =>
		[...(f.ruleset || []), ...(f.banlist || []), ...(f.unbanlist || []), ...(f.restricted || [])]
			.some((r: any) => typeof r === 'string' && NEW_GEN_RULE.test(r));
	for (let i = Formats.length - 1; i >= 0; i--) {
		const f: any = Formats[i];
		if (!f.section && (isNewGen(f) || usesNewGen(f))) Formats.splice(i, 1);
	}
	for (let i = Formats.length - 1; i >= 0; i--) {
		const f: any = Formats[i];
		const next: any = Formats[i + 1];
		if (f.section && (!next || next.section)) Formats.splice(i, 1);
	}
}
EOF
fi

# 2. Build the server
npm install
node build

# 3. Build the game screen (client) and serve it from this server
rm -rf client-src
git clone --depth 1 https://github.com/smogon/pokemon-showdown-client.git client-src
(cd client-src && npm install --no-audit --no-fund && node build)
cp -r client-src/play.pokemonshowdown.com/. server/static/
rm -rf server/static/audio

# 4. Host Showdown's game data here too, so the page never depends on scripts from another site
#    (browsers and ad blockers can block those, which leaves the page stuck on "Loading client...")
cat > /tmp/pbattler-fetch.js <<'EOF'
const fs = require("fs");
const path = require("path");
const FILES = [
	"config/config.js",
	"js/server/chat-formatter.js", "js/battledata.js",
	"data/text/en.js", "data/pokedex-mini.js", "data/pokedex-mini-bw.js", "data/typechart.js",
	"data/graphics.js", "data/pokedex.js", "data/moves.js", "data/items.js", "data/abilities.js",
	"data/search-index.js", "data/teambuilder-tables.js", "data/aliases.js", "data/commands.js",
];
(async () => {
	for (const f of FILES) {
		try {
			const res = await fetch("https://play.pokemonshowdown.com/" + f, {headers: {"User-Agent": "Mozilla/5.0 (PBattler build)"}});
			const text = await res.text();
			if (!res.ok || /^\s*</.test(text)) throw new Error("HTTP " + res.status);
			const dest = path.join("server/static", f === "config/config.js" ? "pb-remote/config.js" : f);
			fs.mkdirSync(path.dirname(dest), {recursive: true});
			fs.writeFileSync(dest, text);
			console.log("hosted", f, text.length, "bytes");
		} catch (e) {
			console.log("could not host", f, "-", e.message, "(the server will fetch it from Showdown instead)");
		}
	}
})();
EOF
node /tmp/pbattler-fetch.js

cat > /tmp/pbattler-page.js <<'EOF'
const fs = require("fs");
const path = require("path");

// Keep settings and teams on this domain (the client assumes play.pokemonshowdown.com otherwise)
const storagePath = "server/static/js/oldclient/storage.js";
let storage = fs.readFileSync(storagePath, "utf8");
const originLine = "Storage.origin = 'https://' + Config.routes.client;";
if (!storage.includes(originLine)) throw new Error("Storage.origin line not found");
storage = storage.replace(originLine, "Storage.origin = location.protocol + '//' + location.hostname;");
fs.writeFileSync(storagePath, storage);

let html = fs.readFileSync("client-src/play.pokemonshowdown.com/testclient-old.html", "utf8");

// Use the locally hosted copy of Showdown's client config if we have it
if (fs.existsSync("server/static/pb-remote/config.js")) {
	html = html.replace('src="https://play.pokemonshowdown.com/config/config.js"', 'src="pb-remote/config.js"');
}

// Connect to this server; no test-client mode, no ?~~server query parsing
html = html.replace("Config.testclient = true;",
	"Config.server = {id: 'pbattler', host: location.hostname, port: 443, httpport: 443, altport: 443, registered: false};");
html = html.replace("if (location.search !== '') {", "if (false) {");
html = html.replace(/<title>[^<]*<\/title>/, "<title>PBattler</title>");
html = html.replace("<h4>Test client</h4>", "<h4>PBattler</h4>");
html = html.replace(/Welcome to the test client![^<]*/, "Welcome to PBattler! Pick a name, then challenge a friend.");
html = html.replace(/<p>&mdash;<strong>Zarel<\/strong>.*?<\/p>/, "");

// Pick names without Showdown's login server (server has noguestsecurity on),
// and load sprites/effects through this server instead of play.pokemonshowdown.com
const shim = `<script>
	if (window.Dex) {
		Dex.resourcePrefix = '/';
		Dex.fxPrefix = '/fx/';
	}
	User.prototype.rename = function (name) {
		name = String(name || '').replace(/[\\|,;]+/g, '').trim();
		if (!/[a-z]/i.test(name)) {
			app.addPopupMessage("Usernames must contain at least one letter.");
			return;
		}
		app.send('/trn ' + name + ',0,');
	};
</script>`;
const storageTag = '<script src="js/oldclient/storage.js"></script>';
if (!html.includes(storageTag)) throw new Error("storage.js tag not found");
html = html.replace(storageTag, storageTag + "\n\t\t" + shim);

// Point every play.pokemonshowdown.com link at this server (it hosts or proxies those files),
// so school / managed Chromebooks that block Showdown still get Pokemon sprites
const SHOWDOWN_URL = /(https?:)?\/\/play\.pokemonshowdown\.com\//g;
html = html.replace(SHOWDOWN_URL, "/");
const walk = dir => fs.readdirSync(dir, {withFileTypes: true})
	.flatMap(e => e.isDirectory() ? walk(path.join(dir, e.name)) : [path.join(dir, e.name)]);
let rewritten = 0;
for (const dir of ["js", "style", "data", "pb-remote"]) {
	const full = path.join("server/static", dir);
	if (!fs.existsSync(full)) continue;
	for (const file of walk(full)) {
		if (!/\.(js|css)$/.test(file)) continue;
		const text = fs.readFileSync(file, "utf8");
		if (!text.includes("play.pokemonshowdown.com/")) continue;
		fs.writeFileSync(file, text.replace(SHOWDOWN_URL, "/"));
		rewritten++;
	}
}
console.log("pointed", rewritten, "files at this server");

// Version-tag local scripts and styles so browsers fetch fresh copies after every deploy
const stamp = Date.now().toString(36);
html = html.replace(/(src|href)="((?:js|style|data|pb-remote)\/[^"?]+)"/g, `$1="$2?pb=${stamp}"`);

fs.writeFileSync("server/static/index.html", html);
fs.writeFileSync("server/static/404.html", '<!DOCTYPE html><script>location.replace("/")</script>');
EOF
node /tmp/pbattler-page.js

rm -rf client-src
echo "PBattler build done"
