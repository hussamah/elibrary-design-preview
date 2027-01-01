#!/usr/bin/env python3
"""Build and prepare the GitHub Pages release with cache-busted entry points."""
from pathlib import Path
import hashlib
import json
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
src = root / "build" / "web"
dst = root / "docs"

subprocess.run([
    "flutter", "build", "web", "--release", "--no-wasm-dry-run",
    "--base-href", "/elibrary-design-preview/", "--no-web-resources-cdn",
    "--pwa-strategy=none",
], cwd=root, check=True)

digest = hashlib.sha256()
for p in sorted(src.rglob("*")):
    if not p.is_file():
        continue
    rel = p.relative_to(src).as_posix()
    if rel in ("flutter_bootstrap.js", "build-version.json", "flutter_service_worker.js"):
        continue
    digest.update(rel.encode())
    digest.update(p.read_bytes())
version = digest.hexdigest()[:16]

bootstrap = src / "flutter_bootstrap.js"
s = bootstrap.read_text()
marker = "_flutter.loader.load("
assert marker in s
s = s[:s.rindex(marker)]
old = '"mainJsPath":"main.dart.js"'
assert old in s or ('"mainJsPath":"main.dart.js?v=' in s)
start = s.index('"mainJsPath":"')
end = s.index('"', start + len('"mainJsPath":"'))
s = s[:start] + '"mainJsPath":"main.dart.js?v=' + version + s[end:]
s += "_flutter.loader.load({});\n"
bootstrap.write_text(s)
(src / "build-version.json").write_text(json.dumps({"version": version}) + "\n")

# Retire any previously installed Flutter service worker.
(src / "flutter_service_worker.js").write_text("""'use strict';
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    await self.registration.unregister();
    const clients = await self.clients.matchAll({type: 'window'});
    for (const client of clients) {
      if (client.frameType === 'top-level') client.navigate(client.url);
    }
  })());
});
""")

dst.mkdir(exist_ok=True)
for p in dst.rglob("*"):
    if p.is_file():
        rel = p.relative_to(dst)
        if str(rel) != ".nojekyll" and not (src / rel).exists():
            p.unlink()
shutil.copytree(src, dst, dirs_exist_ok=True)
(dst / ".nojekyll").touch()
print("Prepared web release", version)
