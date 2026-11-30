#!/usr/bin/env bash
# Render build for PBattler: builds the server, hides Gen 8-9, and hosts the game screen on this domain.
set -e

# 1. Hide Gen 8 and Gen 9 formats (and any section left empty)
if ! grep -q "pbattler-gen-filter" config/formats.ts; then
cat >> config/formats.ts <<'EOF'

// pbattler-gen-filter: hide Gen 8 and Gen 9 formats
for (let i = Formats.length - 1; i >= 0; i--) {
	const f: any = Formats[i];
	if (f.name && /^\[Gen [89]\]/.test(f.name)) Formats.splice(i, 1);
}
for (let i = Formats.length - 1; i >= 0; i--) {
	const f: any = Formats[i];
	const next: any = Formats[i + 1];
	if (f.section && (!next || next.section)) Formats.splice(i, 1);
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

node -e '
const fs = require("fs");
let html = fs.readFileSync("client-src/play.pokemonshowdown.com/testclient-old.html", "utf8");
html = html.replace("Config.testclient = true;",
  "Config.testclient = true;\n\t\t\tConfig.server = {id: \"pbattler\", host: location.hostname, port: 443, httpport: 443, altport: 443, registered: false};");
html = html.replace(/<title>[^<]*<\/title>/, "<title>PBattler</title>");
fs.writeFileSync("server/static/index.html", html);
fs.writeFileSync("server/static/404.html", "<!DOCTYPE html><script>location.replace(\"/\")</script>");
'
rm -rf client-src
echo "PBattler build done"
