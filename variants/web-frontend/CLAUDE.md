# web-app

Customer-facing web app: TypeScript + React (Vite) + Vitest + Playwright. Replace this line and every command
below with your project's own.

## Commands
- Dev server: `npm run dev` (http://localhost:5173)
- Check before reporting done: `scripts/verify.sh` (lint + types + unit tests + build)
- Test a single file: `npx vitest run src/cart/cart.test.ts`
- End-to-end (slow, needs the dev server): `npx playwright test`

## Map
- `src/pages/`: one file per route; `src/components/`: shared UI; `src/lib/api.ts`: the only place that calls the backend
- `src/styles/tokens.css`: colours and spacing; never hard-code a colour in a component
- `tests/e2e/`: Playwright specs; `docs/lessons.md`: lessons log

## Surprises
- `src/generated/` is generated from the OpenAPI schema (`npm run gen:api`): don't edit it by hand.
- Vitest runs in `jsdom`; anything that needs real layout (scroll, sizes) belongs in a Playwright test.
- Env vars must start with `VITE_` to reach the browser, so nothing secret ever goes in one.

## UI changes
- Check the change in a real browser (Playwright MCP or `npx playwright test --headed`) before saying it works.
- Every new interactive element has an accessible name and works with the keyboard.

## Long-running work
- At session start: read `docs/progress.md` (the SessionStart hook already prints its top).
- Work over 30 minutes: write a plan in `docs/plans/` first (template: `docs/plans/000-template.md`).

@AGENTS.md
