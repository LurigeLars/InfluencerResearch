#!/bin/sh
# Install the reviewed Camofox fork commit with the fork's own package-lock.json.
# The fork owns its dependency graph and security overrides; IR only pins the
# commit in runtime/camofox/fork.json. Lifecycle scripts stay disabled and only
# better-sqlite3 is rebuilt from source.
# Usage: install-fork.sh <fork.json> <target directory>
set -eu
pin="$1"
dest="$2"
repo=$(node -e "const p=require(require('path').resolve(process.argv[1]));if(p.repository!=='LurigeLars/camofox-browser')process.exit(3);process.stdout.write(p.repository)" "$pin")
commit=$(node -e "const p=require(require('path').resolve(process.argv[1]));if(!/^[0-9a-f]{40}$/.test(p.commit))process.exit(3);process.stdout.write(p.commit)" "$pin")
mkdir -p "$dest"
cd "$dest"
git init -q
git fetch -q --depth 1 "https://github.com/$repo.git" "$commit"
git checkout -q --detach FETCH_HEAD
test "$(git rev-parse HEAD)" = "$commit"
rm -rf .git
test -f package-lock.json
CAMOFOX_SKIP_DOWNLOAD=1 npm ci --ignore-scripts --omit=dev --no-audit --no-fund
npm_config_build_from_source=true npm rebuild better-sqlite3 --foreground-scripts --no-audit --no-fund
node -e "
const assert = require('node:assert/strict');
assert.equal(require('./package.json').name, '@askjo/camofox-browser');
require('impit');
assert.equal(typeof require('express-rate-limit').rateLimit, 'function');
const Database = require('better-sqlite3');
const db = new Database(':memory:');
assert.equal(db.prepare('select 1 as ok').get().ok, 1);
db.close();
"
