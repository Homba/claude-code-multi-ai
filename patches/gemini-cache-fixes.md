# Gemini MCP Cache Bug Fixes

The `@rlabs-inc/gemini-mcp` package (as of v0.8.x) has bugs in the cache tools that prevent them from working out of the box. These fixes are applied to the locally cached npm package.

## Bug 1: Missing `role: 'user'` on content object

The `gemini-create-cache` tool sends content without a `role` field, causing a 400 error from the Gemini API.

**File:** `~/.npm/_npx/<hash>/node_modules/@rlabs-inc/gemini-mcp/dist/tools/cache.js`

**Fix:** Find the content object construction and add `role: 'user'`:

```javascript
// Before
contents: [{ parts: [{ text: content }] }]

// After
contents: [{ role: 'user', parts: [{ text: content }] }]
```

## Bug 2: Hardcoded model

The cache tool ignores the `GEMINI_FLASH_MODEL` env var and uses a hardcoded model name.

**Fix:** Replace the hardcoded model with:

```javascript
const model = process.env.GEMINI_FLASH_MODEL || 'gemini-2.5-flash';
```

## Bug 3: Missing `.md` MIME type

Markdown files sent to the cache API fail because `.md` isn't in the MIME type map.

**Fix:** Add to the MIME type mapping:

```javascript
'.md': 'text/plain',
```

## Important

- **`npx -y` may overwrite these patches** if it fetches a newer package version. Check after running `npx -y @rlabs-inc/gemini-mcp` if caching stops working.
- The patches are applied to files under `~/.npm/_npx/`. The exact hash directory varies by machine — find it with:
  ```bash
  find ~/.npm/_npx -path '*/gemini-mcp/dist/tools/cache.js' 2>/dev/null
  ```
- These bugs may be fixed in future versions of the package. Check the [changelog](https://www.npmjs.com/package/@rlabs-inc/gemini-mcp) before applying.

## Workaround: Skip Cache

If you don't want to patch, you can use the cache-free workflow:

```
# Instead of gemini-create-cache + gemini-query-cache, just use:
gemini-query with the full briefing inlined in the prompt
```

This works fine for briefings under ~100KB (~25K tokens vs Gemini's 1M window). It costs more tokens per query but avoids the cache bugs entirely.
