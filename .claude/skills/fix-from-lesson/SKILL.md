---
name: fix-from-lesson
description: Fixes an agent or chatbot mistake with the ratchet loop (reproduce RED → constrain → GREEN → log it). Use when the user reports "the bot answered wrong", "the agent broke ... again", or pastes a broken conversation.
---

<!-- The ratchet loop packaged as a skill: every fixed mistake must leave a guard against it coming back. -->

# Fix a mistake with the ratchet loop

1. **Detect:** summarise the mistake in 1 sentence, with evidence (trace, log, conversation with personal data masked).
2. **Diagnose:** what is the harness missing? Missing context · missing constraint · missing check · missing plan.
3. **Reproduce:** write a RED test or eval case before fixing. Run it, paste the red result.
4. **Pick the constraint level** (the lowest that is reliable enough):
   1 a line in CLAUDE.md/AGENTS.md · 2 rule/skill · 3 test/eval · 4 hook/guardrail/CI · 5 generator/schema.
5. **Add the constraint**, then rerun step 3 → it must be GREEN; run `scripts/verify.sh`.
6. **Log it:** add a line to `docs/lessons.md` in the format at the top of the file.

Done when: the reproducing test/eval is green, verify is green, and there is a new line in `docs/lessons.md`.
