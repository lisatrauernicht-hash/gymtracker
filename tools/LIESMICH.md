# Demo und Teil-Version neu bauen

Nach jeder Änderung an index.html:

1. `python3 build_demo.py` baut demo.html (lesbare Arbeits-Demo) aus index.html.
2. `node build_share.js` baut demo-teilen.html, die zusammengepresste Version zum Weitergeben.
   Vorher einmal: `mkdir -p /tmp/minify && cd /tmp/minify && npm i html-minifier-terser@7`

Adressen:
- Arbeits-Demo (lesbar): https://lisatrauernicht-hash.github.io/gymtracker/demo.html
- Link zum Weitergeben (zusammengepresst): https://lisatrauernicht-hash.github.io/gymtracker/demo-teilen.html

Wenn Lisa nach einem „Link zum Weitergeben“ fragt, bekommt sie immer demo-teilen.html.
