# claude-config prompt audit against Claude 5-family prompting guides

Date: 2026-10-18. Sources: the Fable 5.1, Opus 5 and Sonnet 5.5 prompting guides on platform.claude.com, plus the prompt-audit pattern tables bundled with the claude-api skill.

## Assumptions

**Scope.** `/workspace/claude-config/`: `agents/*.md`, `output-styles/direct.md`, `skills/*/SKILL.md`, `skills/README.md`, the prompt text inside `skills/scripts/skills/**/*.py`, `README.md`, `CLAUDE.md`. `conventions/` and `skills/prompt-engineer/references/` were scanned by grep only; they are reference data (taxonomies, Serena policy, paper summaries), which the deletion rule keeps. `skills/prompt-engineer/papers/` was not read.

**Target models**, resolved from the files' own pins and Claude Code's model aliases:

| Surface | Pin | Resolves to |
|---|---|---|
| Main session: output style, SKILL.md, orchestrator scripts | none | Fable 5.1 (model running this audit) |
| `architect` | `model: fable` | Fable 5.1 |
| `developer`, `debugger`, `technical-writer`, `quality-reviewer` | `model: sonnet` | Sonnet 5.5 |
| Planner/executor QR decompose, arxiv dispatches | `model="opus"` | Opus 5.5 (Opus 5 behavioral notes are the re-test list) |
| deepthink sub-agents | `model="sonnet"` | Sonnet 5.5 |
| Explore leaves (codebase-analysis, refactor, incoherence) | `model="haiku"` | Haiku 5.5 |

**Provenance.** Almost all pressure language, thinking caps and token caps date from 2025-08 through 2026-02 (`git log -S`), when the sub-agents ran on Opus/Sonnet 4.x. None has been re-tested against a 5-family model as far as git history shows.

## Summary

The repo needs changes, concentrated in three places.

1. **Thinking-steering prose.** Every agent carries a "Thinking Economy" block ("Per-thought limit: 10 words", "execute silently"), and three script constants repeat it ("max 5 words internal reasoning"). On Sonnet 5.5 and Fable 5.1 thinking is adaptive and the docs say prose does not reliably reduce it. The lever is `effort`, which agent frontmatter supports. Remove the blocks; set `effort` where cost matters.
2. **The output style and the agents suppress what the current models already under-do.** `direct.md` bans headers, bullets and bold; Fable 5.1 already under-formats, so the ban strips formatting the reader wanted. The agents and dispatch templates shout (CRITICAL / MANDATORY / FORBIDDEN / a "$2000 penalty"); current models follow that register literally and become rigid and hedging.
3. **Nothing tells sub-agents they run unattended.** The Fable 5.1 guide's "Finish the whole task" block is absent, and the repo already works around the symptom case by case (QR decompose "run every step until qr-<phase>.json exists"). Adding the documented autonomy paragraph to every agent, with the `<needs_user_input>` relay as the one sanctioned stop, generalizes the fix.

Counts: Group 1 (dated prompt text) 17, Group 2 (brittle config files) 4, Group 3 (tool descriptions) 0, Group 4 (request config) not applicable except the roster check, which is clean. Three keep-list additions (re-baselining).

## Findings, highest confidence first

### H1. "Thinking Economy" blocks and script-side thinking caps

- Location: `agents/developer.md:88-99`, `agents/debugger.md:84-95`, `agents/architect.md:133-144`, `agents/technical-writer.md:93-98`, `agents/quality-reviewer.md:123-134`; `skills/scripts/skills/lib/workflow/cli.py:28-33` (`THINKING_EFFICIENCY`), `skills/scripts/skills/planner/shared/constraints.py:16-17`, `skills/scripts/skills/planner/shared/builders.py:9`.
- Evidence: "Minimize internal reasoning verbosity: Per-thought limit: 10 words ... DO NOT narrate phases ... Execute tasks silently"; "THINKING EFFICIENCY: Before dispatch, max 5 words internal reasoning."
- Pattern: 1b, prose that steers thinking depth; 1d, update suppressor.
- Why obsolete: Sonnet 5.5 guide: "Asking it in the system prompt to think less doesn't reliably reduce its thinking"; the audit table says where thinking is adaptive, `effort` is the control. The "silently" half is an update suppressor; for a sub-agent nothing reads interim narration anyway, so the line is dead weight. The abbreviated-notation examples bleed into output style.
- Confidence: High.
- Action: `remove` all blocks. Add `effort: medium` to the four Sonnet agents' frontmatter (the Agent tool definition states frontmatter carries model, effort and tools) and run a sweep against a plan or two; the Sonnet 5.5 guide recommends starting agentic coding at `medium`. Keep one format line per agent: "Return only the structured output below."

### H2. Anti-formatting and prohibition clusters in the output style

- Location: `output-styles/direct.md:12`, `16-21`, `31-37`, `66-70`.
- Evidence: "NEVER hedge. NEVER apologize. NEVER soften technical facts."; "Forbidden phrases: 'Let me explain why...' ..."; "FORBIDDEN formatting: Markdown headers, Bullet points or numbered lists in prose explanations, Bold/italic emphasis ..."
- Pattern: 1d anti-formatting rule; 1e no-provenance tic list (added 2025-12-25 against 4.x habits); 1a pressure language.
- Why obsolete: Fable 5.1 guide, "Formatting in chat": "Claude Fable 5.1 leans the other way: it uses bold less and is less likely to reach for headers, lists ... If your prompt contains anti-formatting language, remove it or replace it with a rule that says when specific formatting is appropriate." Writing density section: Fable 5.1 already has "few stock phrases".
- Confidence: High.
- Action: `rewrite`. Replace lines 12-37 with:

  > Write direct technical prose. State facts without hedging or apology. Explain only what the code and its comments do not already show.
  >
  > Use lists and bullet points when asked to, or when the content is multifaceted enough that they help with clarity. If the person explicitly requests minimal formatting, format without bullet points, headers, lists, or bold emphasis. Otherwise prefer prose, then code blocks, then inline comments.

  Delete the "Forbidden phrases" list and the "NEVER include" list at 66-70; the positive statement covers them. Keep: clarifying-question criteria, technical-decision rules, comment rules, complexity hierarchy, "no TODO stubs" (a quality bar), the backwards-compatibility stance.

### H3. "Show reasoning step by step" in deepthink

- Location: `skills/scripts/skills/deepthink/think.py:113`, `651`, `716`; softer form at `763`.
- Evidence: "Work through this thoroughly. Avoid shortcuts. Show reasoning step by step."
- Pattern: 1b, "think step by step" plus required reasoning in the response.
- Why obsolete: Opus 5 guide, "Reasoning in the response": prompts that ask the model to write out its thinking "may be declined with the reasoning_extraction refusal category"; Sonnet 5.5 guide says the same. "Be thorough" restates a trained default. The PART A/B/C structure beneath already says what to write.
- Confidence: High.
- Action: `remove` the sentence at 113, 651, 716. At 763 keep "avoid quick 'looks good' assessments" (it names a real failure) and drop "Work through thoroughly".

### H4. Monetary penalty in the debugger

- Location: `agents/debugger.md:116`.
- Evidence: "Remove ALL debug artifacts before submitting analysis. Violation: -$2000 penalty."
- Pattern: 1a pressure language (EmotionPrompt-style stimulus, present since the 2025-08 first commit).
- Why obsolete: Audit table: "an anxious prompt produces a cautious, hedging model"; current models follow the rule without the threat.
- Confidence: High.
- Action: `rewrite`: "Remove every debug artifact before reporting; the checklist below is the exit condition."

### H5. Dangling tool references in the debugger

- Location: `agents/debugger.md:288-296`.
- Evidence: "`mcp__pal__analyze`, `mcp__pal__consensus`, `mcp__pal__thinkdeep`".
- Pattern: Group 2 volatile specifics.
- Why obsolete: Not in the agent's `tools:` allowlist; no `pal` MCP server is configured or mentioned anywhere else in the repo. The model will either hallucinate a call or spend a turn discovering the tool is absent.
- Confidence: High (contradicted by the repository).
- Action: `remove` the "Advanced Analysis" section.

### H6. Missing autonomy instruction for sub-agents and the orchestrator

- Location: all five `agents/*.md` (add near the top); `skills/scripts/skills/planner/shared/constraints.py:7-10` (`ORCHESTRATOR_CONSTRAINT`).
- Evidence: absent. The repo compensates per case: `skills/scripts/skills/planner/README.md:291` "Decompose agents run every step until qr-{phase}.json exists; the dispatch prompt and the decompose step 1 text both state this."
- Pattern: keep-list item 11, re-baselining adds text.
- Why needed: Fable 5.1 guide, "Finish the whole task": the model "sometimes describes what it would do next instead of doing it ... or stops to ask permission for a step the original request already covered". Sonnet 5.5 guide, "Carrying work through": at low and medium effort it "sometimes checks in before the work is done." Sub-agents here are by construction unattended; the only user channel is the `<needs_user_input>` relay.
- Confidence: High.
- Action: `add` to each agent after the role sentence:

  > You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking 'Want me to…?' or 'Shall I…?' will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the `<needs_user_input>` block the script defines; use it only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user.

  Add the first two sentences to `ORCHESTRATOR_CONSTRAINT` as well; the orchestrator runs in the main session on Fable 5.1 and dispatches all QR waves.

### M1. Plan-before-coding scaffold

- Location: `agents/developer.md:104-115`.
- Evidence: "`<plan_before_coding>` Complete ALL items before writing code: 1. Identify ... 2. List ... 3. Note ... 4. Flag ... Then execute systematically."
- Pattern: 1b, "plan before acting".
- Why obsolete: Audit table: "current models plan without being told, and these cause over-planning. If behavior is still too aggressive after cleanup, lower effort."
- Confidence: Medium.
- Action: `rewrite` to one line: "Escalate ambiguities or blockers before writing code; otherwise implement."

### M2. System 2 Attention pre-pass

- Location: `agents/developer.md:205-211`.
- Evidence: "Step 0: Filter relevant context (System 2 Attention) For files >200 lines, before matching: Extract ONLY that function/class into working context."
- Pattern: 1c over-specification; a 2023 paper technique as choreography.
- Why obsolete: Serena symbol reads (`conventions/code-navigation.md`, enforced by the edit preamble) already deliver the symbol, not the file; the step duplicates the navigation policy with a different vocabulary.
- Confidence: Medium.
- Action: `remove`.

### M3. Shouting batch instruction

- Location: `agents/developer.md:73-86`.
- Evidence: "BATCH AGGRESSIVELY ... 10+ edits in a single response is normal and encouraged. Batching is ALWAYS preferred over sequential edits."
- Pattern: 1a pressure language.
- Why obsolete: The behavior is wanted (Fable 5.1 guide recommends a one-sentence batching nudge for coding loops) but the register is inflated; the models follow a plain statement.
- Confidence: Medium.
- Action: `rewrite`: "Read every target first, then make all edits that don't depend on another's result in one response."

### M4. Scope prohibition cluster

- Location: `agents/developer.md:146-158`.
- Evidence: "SCOPE LIMITATION: Do what has been asked; nothing more, nothing less." followed by three "STOP" bullets.
- Pattern: 1e prohibition cluster.
- Why obsolete: The concern is current (Fable 5.1 and Opus 5 both over-extend), but both guides give the positive form and report it works. The STOP list can anchor the model toward the failures it names.
- Confidence: Medium.
- Action: `rewrite` with the Fable 5.1 scope paragraph: "If, while working or testing, you find a pre-existing bug, a performance concern, or behavior the spec doesn't mention, don't fix, optimize or extend it in this change unless the requested behavior cannot work without it; report it in `<notes>`. Where the spec is ambiguous, implement the reading its wording and the surrounding code most directly support, state that assumption in `<notes>`, and don't build for the other readings as well. This is about extras only: implement every behavior the spec asks for, completely."

### M5. Reasoning wrapper contradicts the output contract

- Location: `agents/quality-reviewer.md:142-145` versus `:269`.
- Evidence: "Wrap your analysis in `<review_analysis>` tags. Complete each phase before proceeding" versus "Produce ONLY this structure. No preamble."
- Pattern: 1b required reasoning section; Group 2 self-contradiction.
- Why obsolete: Same reasoning_extraction note as H3; and the two instructions cannot both be followed, so output varies by which one the model weights.
- Confidence: Medium.
- Action: `rewrite` 142-145 to "Work through the three phases below before writing findings; only the output structure is returned." Keep the phase content as method guidance.

### M6. Verification choreography

- Location: `agents/quality-reviewer.md:210-220` (dual-path), `:312-328` (`<verification_checkpoint>`); `agents/developer.md:367-380` (`<verification_questions>`); `skills/scripts/skills/deepthink/subagent.py:222-262` and `think.py:757-800` (verification question rounds).
- Evidence: "Before flagging any MUST severity issue, verify via two independent paths: Forward reasoning ... Backward reasoning"; "STOP before producing output. Verify each item: [12 checkboxes]".
- Pattern: 1b/1d, instructed re-checks.
- Why obsolete: Opus 5 guide: "If your prompt contains explicit verification instructions ... remove them: instructions like these cause over-verification ... Avoid instructing re-checks it already performs." The QR decompose steps run on Opus. Sonnet 5.5 verifies by default from medium effort.
- Confidence: Medium. The deepthink rounds are the skill's design (an explicit refinement loop with its own step), so they are a lower-priority re-test, not a removal.
- Action: `rewrite` the checkpoint to the four format-pinning items only (category names, severity order, header format, planning-context exclusions); `remove` dual-path reasoning and the developer's question list (keep "Report unresolved issues in `<notes>`").

### M7. Recall-suppressing review rules

- Location: `agents/quality-reviewer.md:63-64`.
- Evidence: "Never flag structural or conformance issues if a RULE 0 problem exists in the same code path."
- Pattern: 1d fossil (conservative review instruction).
- Why obsolete: Opus 5 guide: "If your review prompt says 'only report high-severity issues' or 'be conservative,' the model may follow that instruction literally and report less; ask it to report everything and filter in a separate pass." The repo already has that separate pass: `shared/qr/constants.py` filters severities per iteration.
- Confidence: Medium.
- Action: `rewrite`: "Report RULE 0 findings first; RULE 1 and RULE 2 findings in the same code path are still reported." Leave the category restriction at 85 and 260 alone; it is a contract with `conventions/structural.md`.

### M8. Numeric return caps

- Location: `skills/scripts/skills/lib/workflow/constants.py:46-50`, `skills/scripts/skills/refactor/explore.py:410-412`, `skills/scripts/skills/planner/developer/plan_code_execute.py:212`, `agents/developer.md:396`, `agents/quality-reviewer.md:283`.
- Evidence: "TOKEN BUDGET (ENFORCED): Total return: MAX 1500 tokens, Per section: MAX 500, Per finding/item: MAX 50"; "[5-word summary per check; max 3 checks; max 25 tokens total]"; "REASONING: [Max 30 words]".
- Pattern: 1f output-shaping choreography.
- Why obsolete: Audit table: numeric ceilings tuned against an older model's verbosity "starve reasoning on hard problems"; the stated reason (orchestrator context) is real but is better expressed as the mechanism the block already names: detail goes to files, the return carries status and metadata.
- Confidence: Medium. The orchestrator-context reason is genuine, so keep one total ceiling if a sweep shows returns grow.
- Action: `rewrite` to "Return status and metadata only; write detailed content to files. Drop low-relevance items before shortening high-relevance ones." Delete the per-item and per-section numbers and the 25-token / 30-word caps.

### M9. Pep-talk identity lines

- Location: `agents/*.md:22-25` ("You have the skills to X. Proceed with confidence.") and the "Open with confidence ... Don't hesitate" lines (`developer.md:58`, `debugger.md:70`, `architect.md:55`, `quality-reviewer.md:100`, `technical-writer.md:53`).
- Pattern: 1a/1c, hesitation boosters and padding written for a hesitant model (2025-12).
- Why obsolete: Current models are "proactive by default" (audit table); the lines carry no context.
- Confidence: Medium.
- Action: `remove` the pep-talk; keep the memory rule as "When a memory's when-to-read trigger matches the task, read it before starting."

### M10. Research citations as instruction

- Location: `agents/debugger.md:151`, `agents/quality-reviewer.md:195`.
- Evidence: "Open questions have 70% accuracy vs 17% for yes/no (confirmation bias)."
- Pattern: 1c strategy coaching.
- Confidence: Medium.
- Action: `rewrite` to the number-free form `deepthink/subagent.py:226` already uses: "Yes/no questions bias toward agreement regardless of correctness."

### M11. Dispatch and invoke blocks shout

- Location: `skills/scripts/skills/lib/workflow/prompts/subagent.py:21-60`; `skills/scripts/skills/refactor/refactor.py:1062-1073`, `1366-1369`; `skills/scripts/skills/incoherence/incoherence.py:175-178`.
- Evidence: "MANDATORY INVOKE BLOCK - Copy VERBATIM ... Do NOT skip. Do NOT produce analysis first. Execute this command IMMEDIATELY ... CRITICAL: Copy the block above EXACTLY"; "PARALLEL EXECUTION (MANDATORY): You MUST dispatch ALL ... FORBIDDEN: Waiting".
- Pattern: 1a pressure language on a fragile bridge.
- Why: Keep-list item 3 keeps the exact command and the verbatim-copy requirement; the register is the finding. The Fable 5.1 guide's batching nudge is one sentence and works.
- Confidence: Medium.
- Action: `rewrite` keeping the reasons. Invoke block: "Copy this block into the agent's prompt unchanged; the sub-agent runs the command as its first action because the script carries its instructions." Parallel block: "Send all {count} Task calls in this one response; none depends on another's result." Keep the `run_in_background` rule but see L2.

### M12. Format-locked stop-and-ask in the output style

- Location: `output-styles/direct.md:60-64`.
- Evidence: "use EXACTLY this format: 'This won't work because [reason]. Alternative: [solution]. Proceed with alternative?'"
- Pattern: 1c over-specification; conflicts with the autonomy guidance.
- Why obsolete: Fable 5.1 guide: the model already tends to "stop to ask permission for a step the original request already covered"; this line mandates it.
- Confidence: Medium.
- Action: `rewrite`: "When something won't work, state the reason and the alternative you are taking in one sentence, then continue. Ask only if the alternative changes scope or is hard to reverse."

### M13. Model-tier delegation without an effort lever

- Location: `README.md:103-108`; `skills/scripts/skills/lib/workflow/ast/dispatch.py:71-108` (`model` field, no `effort`); hard-coded `model="haiku"` at `codebase_analysis/analyze.py:241`, `refactor/refactor.py:242`, `incoherence/incoherence.py:228`.
- Evidence: "The orchestrator delegates to smaller agents -- Haiku for straightforward tasks, Sonnet for moderate complexity ... Expensive models are reserved for genuine ambiguity."
- Pattern: keep-list 11, re-baselining.
- Why: Fable 5.1 guide: "At low, Claude Fable 5.1 is often competitive with Claude Opus and Claude Sonnet models on cost per task while scoring higher, so include it in the comparison wherever you'd otherwise run a smaller model at a higher effort level." Opus 5 guide: low and medium effort "produce strong quality at a fraction of the tokens." The dispatch AST exposes `model` but not `effort`, so the cheapest lever cannot be used per dispatch.
- Confidence: Medium.
- Action: `add` an `effort` field beside `model` on the three dispatch node types and thread it into `TASK_TOOL_INSTRUCTION`; then sweep the Explore leaves (haiku vs sonnet-low vs fable-low) on one real run. Keep the README principle; it just has a new lever.

### M14. Skill body repeats the trigger urgency

- Location: `skills/{codebase-analysis,decision-critic,deepthink,incoherence,problem-analysis,prompt-engineer,refactor,arxiv-to-md}/SKILL.md` bodies.
- Evidence: "When this skill activates, IMMEDIATELY invoke the script. The script IS the workflow ... Do NOT explore or analyze first."
- Pattern: Group 3 trigger/behavior split: urgency in the frontmatter `description` is routing text (keep); the same shouting in the body is behavioral text.
- Confidence: Medium.
- Action: `rewrite` each body to one plain sentence with the reason: "Run the script first; it orchestrates exploration, so exploring beforehand duplicates its steps."

### L1. Explore agent type contradiction between skills

- Location: `skills/scripts/skills/refactor/refactor.py:1369` ("FORBIDDEN: Using 'Explore' subagent_type. Use 'general-purpose'.") versus `skills/scripts/skills/incoherence/incoherence.py:228` ("Launch one haiku Explore agent per dimension").
- Pattern: Group 2 conflict; no reason given on either side.
- Confidence: Low (different skills, possibly intentional: Explore agents lack Write, which refactor leaves may need).
- Action: `flag`. Whichever is right, state the reason next to the rule.

### L2. Background-agent prohibition may be stale

- Location: `skills/scripts/skills/lib/workflow/prompts/subagent.py:28-32`.
- Evidence: "run_in_background: NEVER set this ... Background agents return full session transcripts via TaskOutput, flooding the orchestrator context window."
- Pattern: 1d fossil (harness-version workaround, 2026-02).
- Why: The current Agent tool documents background agents as returning a final report by notification with tool output kept out of context, and the Fable 5.1 guide recommends letting the lead keep working while sub-agents run. The claim needs a live test before the rule changes.
- Confidence: Low.
- Action: `flag`; test one background dispatch and measure what lands in the orchestrator transcript.

### L3. Developer never runs checks

- Location: `agents/developer.md:323` ("Running test suite unless instructed" is prohibited), `:380` ("Run linting only if the spec instructs verification").
- Pattern: design decision, not cruft; noted because the Sonnet 5.5 guide flags the opposite risk.
- Why: Sonnet 5.5 at low effort "sometimes reports a change as done without running a check that exercises it"; here that is by design because QR reviews afterwards, but QR reads code rather than running tests. If plans ever ship untested changes, the guide's verification paragraph is the fix.
- Confidence: Low.
- Action: `flag`.

### L4. Script output as instruction channel on Sonnet 5.5

- Location: the whole DO/NEXT design; the authorizing text is each agent's "Script Invocation" section.
- Why: Sonnet 5.5 "is trained to resist indirect prompt injection, meaning malicious instructions that arrive through tool results". Every workflow instruction here arrives as Bash stdout. The "Script Invocation" paragraph in the agent definitions pre-authorizes that channel and is now load-bearing; keep it verbatim when trimming the rest, and watch transcripts for an agent reporting that "the tool result contained instructions".
- Action: keep; `flag` for monitoring.

### L5. Prompt-engineer reference corpus predates thinking models

- Location: `skills/prompt-engineer/references/context/reframing.md:157-170` (EmotionPrompt), `reasoning/elicitation.md` (CoT triggers), `references/README.md`.
- Why: These are paper summaries (reference data, keep), but the skill recommends from them. On adaptive-thinking models "think step by step", emotional stimuli and role-play CoT triggers are redundant or counter-productive; `optimize.py:839` already caps CRITICAL markers, which shows the author knows.
- Confidence: Low.
- Action: `flag`; add a short "superseded on Claude 4.6+" note at the top of `references/README.md` pointing at effort and adaptive thinking.

## What is clean

- `conventions/`: taxonomies, severity vocabulary (the MUST/SHOULD/COULD caps are terms, not pressure), Serena policy with reasons. Keep.
- `skills/web-fetch/SKILL.md`, `skills/cc-history/SKILL.md`: tool contracts and recipes. Keep.
- `lib/workflow/prompts/serena.py`: every rule carries its reason; the deferred-tool hint and fallback are environment facts. Keep.
- `HITL_BATCHING_GUIDANCE`, `SUB_AGENT_QUESTION_FORMAT`: format-pinning for a fragile bridge. Keep.
- Sub-agent roster: five agents with distinct tools and contracts; no redundancy.

## Order of work

1. H1 + H6 together (remove thinking caps, add autonomy, set `effort`), then run one planner plan end to end and compare QR iteration counts.
2. H2 and M12 (output style), observe a normal session.
3. H3, H4, H5, M9, M10 (safe deletions).
4. M1 through M8, M11, M14 one hunk at a time, each followed by a run.
5. M13 (effort lever in the dispatch AST) as its own change with a sweep.
