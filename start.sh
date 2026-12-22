#!/bin/sh
# Railway mounts a single volume at /data (NOT /app/data: that would shadow
# Showdown's own game-data directory). The server's persistent dirs (logs/,
# config/) are symlinked into it; everything else lives in the image.
mkdir -p /data/logs /data/config

# A syntax error in formats.ts stops the server from starting, and the volume
# keeps the file across redeploys. Set a broken one aside so the default is
# seeded in its place below. Run from /app so that esbuild resolves.
formats=/data/config/formats.ts
if [ -f "$formats" ] && ! (cd /app && node -e '
  const code = require("fs").readFileSync(process.argv[1], "utf8");
  require("esbuild").transformSync(code, {loader: "ts", logLevel: "error"});
' "$formats"); then
  backup="$formats.broken-$(date -u +%Y%m%dT%H%M%SZ)"
  mv "$formats" "$backup"
  echo "WARNING: formats.ts has a syntax error (above). Moved it to $backup and restored the default."
fi

# Seed missing config files from the pristine copy baked into the image
# (cp -n never overwrites user edits, e.g. config.js or usergroups.csv).
cp -rn /app/config-dist/. /data/config/ 2>/dev/null || true
if [ ! -f /data/config/config.js ]; then
  cp /app/config-dist/config.js /data/config/config.js
fi

# Subdirectories the server expects on a fresh volume.
mkdir -p /data/logs/repl /data/logs/chat /data/logs/modlog \
         /data/logs/tickets /data/logs/battles /data/logs/users

# Replace the image's dirs with symlinks into the volume (idempotent; the
# rm is required because ln -sfn cannot replace an existing real directory).
rm -rf /app/logs /app/config
ln -sfn /data/logs /app/logs
ln -sfn /data/config /app/config

# Railway assigns a dynamic port via $PORT; Showdown accepts the port as argv[1].
cd /app
exec node pokemon-showdown "${PORT:-8000}"
