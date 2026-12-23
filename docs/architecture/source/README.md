# Architecture diagram sources

- `elements.json` is the source of the diagram, in the compact element format used by the Excalidraw MCP that drew it.
- `export.html` / `export.js` regenerate `architecture.svg` from `elements.json` with the official `@excalidraw/utils` library, with the Virgil font embedded so GitHub renders it without fetching fonts.

Regenerate (Node + Playwright with Chromium):

```sh
cd docs/architecture/source
npm pack @excalidraw/utils@0.1.2 && tar -xzf excalidraw-utils-0.1.2.tgz && cp package/dist/excalidraw-utils.min.js .
npm pack @excalidraw/excalidraw@0.18.1 && tar -xzf excalidraw-excalidraw-0.18.1.tgz && cp package/dist/prod/fonts/Virgil/Virgil-Regular.woff2 .
node export.js && mv architecture.svg ..   # CHROME=/path/to/chrome when Playwright has no browser of its own
```

Downloaded files are git-ignored.
