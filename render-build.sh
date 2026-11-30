#!/usr/bin/env bash
# Render build for PBattler: builds the server, hides Gen 8-9, and hosts the game screen on this domain.
set -e

# 1. Hide Gen 8, Gen 9 and Champions formats, anything built on them, and any section left empty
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

cat > /tmp/pbattler-page.js <<'EOF'
const fs = require("fs");

// Keep settings and teams on this domain (the client assumes play.pokemonshowdown.com otherwise)
const storagePath = "server/static/js/oldclient/storage.js";
let storage = fs.readFileSync(storagePath, "utf8");
const originLine = "Storage.origin = 'https://' + Config.routes.client;";
if (!storage.includes(originLine)) throw new Error("Storage.origin line not found");
storage = storage.replace(originLine, "Storage.origin = location.protocol + '//' + location.hostname;");
fs.writeFileSync(storagePath, storage);

let html = fs.readFileSync("client-src/play.pokemonshowdown.com/testclient-old.html", "utf8");

// Connect to this server; no test-client mode, no ?~~server query parsing
html = html.replace("Config.testclient = true;",
	"Config.server = {id: 'pbattler', host: location.hostname, port: 443, httpport: 443, altport: 443, registered: false};");
html = html.replace("if (location.search !== '') {", "if (false) {");
html = html.replace(/<title>[^<]*<\/title>/, "<title>PBattler</title>");
html = html.replace("<h4>Test client</h4>", "<h4>PBattler</h4>");
html = html.replace(/Welcome to the test client![^<]*/, "Welcome to PBattler! Pick a name, then challenge a friend.");
html = html.replace(/<p>&mdash;<strong>Zarel<\/strong>.*?<\/p>/, "");

// Pick names without Showdown's login server (server has noguestsecurity on)
const shim = `<script>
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

// Version-tag local scripts and styles so browsers fetch fresh copies after every deploy
const stamp = Date.now().toString(36);
html = html.replace(/(src|href)="((?:js|style|data)\/[^"?]+)"/g, `$1="$2?pb=${stamp}"`);

fs.writeFileSync("server/static/index.html", html);
fs.writeFileSync("server/static/404.html", '<!DOCTYPE html><script>location.replace("/")</script>');
EOF
node /tmp/pbattler-page.js

rm -rf client-src
echo "PBattler build done"
