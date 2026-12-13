#!/usr/bin/env python3
"""Repackages build/web as build/web_gz: the 40 MB wasm gzipped to ~10 MB.

For static hosts that cap file sizes or don't compress. A small script added to
index.html wraps fetch(): a request for index.wasm loads index.wasm.bin instead
and inflates it in the browser with DecompressionStream (if the host already
inflated it, the bytes pass through untouched).

    python3 tools/package_web_compressed.py
"""
import gzip
import pathlib
import shutil

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "build" / "web"
DST = ROOT / "build" / "web_gz"

SHIM = """<script>
(() => {
  const realFetch = window.fetch.bind(window);
  window.fetch = async (url, init) => {
    const u = String(url instanceof Request ? url.url : url);
    if (!u.split('?')[0].endsWith('.wasm')) return realFetch(url, init);
    const res = await realFetch(u.replace(/\\.wasm(\\?.*)?$/, '.wasm.bin'), init);
    if (!res.ok) return res;
    const buf = new Uint8Array(await res.arrayBuffer());
    let body = buf;
    if (buf[0] === 0x1f && buf[1] === 0x8b) {
      const stream = new Blob([buf]).stream().pipeThrough(new DecompressionStream('gzip'));
      body = new Uint8Array(await new Response(stream).arrayBuffer());
    }
    return new Response(body, { status: 200, headers: { 'Content-Type': 'application/wasm' } });
  };
})();
</script>
"""

META = ('<meta name="claude:search" content="Battleships is a top-down space shooter where you build a '
        'warship from grid parts, fly out to fight procedurally built enemy ships, salvage their scrap and '
        'blueprints, and return to the station to refit. Neon vector art on a starfield. A ship-builder '
        'arcade game in the spirit of Reassembly and Bubble Tanks.">\n')


def main() -> None:
    if DST.exists():
        shutil.rmtree(DST)
    DST.mkdir(parents=True)
    for f in SRC.iterdir():
        if f.name == "index.wasm":
            data = f.read_bytes()
            (DST / "index.wasm.bin").write_bytes(gzip.compress(data, 9))
        elif f.name == "index.html":
            html = f.read_text()
            html = html.replace("<title>", META + "<title>", 1) if "claude:search" not in html else html
            html = html.replace("</head>", SHIM + "</head>", 1)
            (DST / "index.html").write_text(html)
        else:
            shutil.copy2(f, DST / f.name)
    for f in sorted(DST.iterdir()):
        print(f"{f.stat().st_size:>10}  {f.name}")


if __name__ == "__main__":
    main()
