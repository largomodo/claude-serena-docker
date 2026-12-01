<!-- planner-state: state_dir=/tmp/planner-e007kgw8 plan_id=1a431be5-19bf-4a32-82f3-a6ee8c3908a9 created_at=2026-10-18T18:03:00.558132 -->
# Plan

## Overview

claude-config's prompt surface (five agent definitions, the Direct output style, eight script-driven SKILL.md bodies, and the workflow-script prompt constants) was authored against Opus/Sonnet 4.x between 2025-08 and 2026-02. It now runs on the Claude 5 family (Fable 5.1 main session and architect, Sonnet 5.5 for the four sonnet-pinned agents, Opus 5.5 for QR decompose). The audit at /workspace/plans/claude-config-model-audit.md documents 20 findings (H1-H6, M1-M14) where that text is wrong for these models: prose thinking caps that cannot reduce adaptive thinking (the lever is effort), anti-formatting rules that strip formatting Fable 5.1 already under-uses, all-caps pressure language that makes current models rigid and hedging, explicit verification choreography that causes Opus 5 to over-verify, a missing autonomy statement so sub-agents end turns early or ask permission through a channel that does not exist, dangling mcp__pal tool references, numeric return caps tuned to older verbosity, and a dispatch layer that carries model but not effort.

**Approach**: Apply the audit's replacement text finding by finding, one commit-sized hunk per finding so behavioral effects attribute. Agents: remove Thinking Economy, pep-talk and research-citation lines; add the Fable 5.1 autonomy paragraph naming <needs_user_input> as the one sanctioned stop; set effort: medium in the four sonnet agents' frontmatter (Claude Code 2.1.302 agent schema: effort low|medium|high|xhigh|max); rewrite scope, batching, review-rule and verification text to positive, reasoned, normal-register form. Output style: replace prohibition clusters with the conditional formatting rule and a state-and-continue error rule. Scripts: delete the three THINKING_EFFICIENCY copies and their injection code, add the autonomy sentences to ORCHESTRATOR_CONSTRAINT, rewrite the invoke/parallel/xml-mandate bridges at normal volume keeping every requirement with its reason, replace numeric return caps with the detail-to-files mechanism, delete the dead SUBAGENT_RETURN_BUDGET, and thread an optional effort parameter through the plain-text dispatch builders and the three AST dispatch nodes so scripts can set effort per dispatch (no call site sets it yet; the sweep is manual). SKILL.md bodies get one plain sentence; frontmatter descriptions are untouched. Each milestone ends with the project test suite plus guard tests that pin the fragile bridges and the autonomy sentence, and the plan carries a manual probe recipe because behavioral evals are out of scope.

## Planning Context

### Decision Log

| ID | Decision | Reasoning Chain |
|---|---|---|
| DL-001 | The autonomy paragraph lives in each of the five agent definition files, immediately after the role sentence, and names <needs_user_input> (script runs) or the file's escalation block (free-form runs) as the one way to reach the user; no shared constant injects it from cli.py and no single dispatch prompt carries it. The orchestrator gets its own scoped variant (DL-014), not the sub-agent sentences | Agent definitions are the only surface loaded on every invocation, script-driven or free-form -> the debugger has no planner script and the other four also run ad hoc, so a cli.py step-1 injection or a single dispatch prompt (the QR decompose one the repo patches today) would miss those turns -> the paragraph names <needs_user_input> as the one stop, which only makes sense in the file that also carries the escalation block -> one paragraph per definition reaches every turn -> the sub-agent sentences say the user cannot answer mid-task, which is true for a sub-agent (its only channel is the relay) and false for the main session (AskUserQuestion is interactive), so the orchestrator constant cannot carry them verbatim; DL-014 scopes the orchestrator text to the relay. The pep-talk line each paragraph replaces is the M9 identity line at the file top; the remaining M9 remnants (memory and Tools wording) are plain register rewrites under DL-017 |
| DL-002 | effort: medium is set in the frontmatter of developer, debugger, quality-reviewer and technical-writer; architect (model: fable) keeps the session default | Sonnet 5.5 guide: prose cannot reliably reduce thinking, effort is the control, start agentic coding at medium -> Claude Code 2.1.302 agent-definition schema (probed in the installed binary) accepts effort as one of low|medium|high|xhigh|max and the Agent tool states model, reasoning effort and tools come from the definition frontmatter -> frontmatter is the one place that applies to every dispatch of that agent without touching dispatch text -> medium is the documented starting point; the risk register records the raise-to-high fallback if a probe shows under-verification |
| DL-003 | All three THINKING_EFFICIENCY copies (lib/workflow/cli.py, planner/shared/builders.py, the lines inside ORCHESTRATOR_CONSTRAINT_EXTENDED) are deleted together with their injection code in cli.py, planner.py and executor.py; nothing replaces them | The constants exist to shorten thinking -> on Fable 5.1 and Sonnet 5.5 thinking is adaptive and prose does not shorten it, so the text has no live purpose -> the 'symbolic notation' examples bleed into output style, which is a harm, not a neutral -> a neutral replacement line would still be a step-1 token cost with no behavior behind it -> delete the constants and the step==1 branches that append them; the Serena preamble injection in the same cli.py branch stays -> the deletion is covered by tests that already exercise step 1: tests/test_workflow_steps.py runs every step of every discovered workflow (a leftover NameError or import of the deleted name fails there), tests/test_serena_policy.py::test_leaf_scripts_inject asserts step-1 stdout of deepthink.subagent, codebase_analysis.subagent and refactor.explore starts with the title then the Serena preamble (the branch must still emit the preamble), and test_orchestrators_do_not_inject reads planner.py and executor.py text, whose THINKING_EFFICIENCY import and step==1 block go in the same hunk; tests/test_prompt_register.py (M-003) adds the hasattr checks that pin the absence |
| DL-004 | effort travels as an optional keyword parameter (default None) on task_tool_instruction, subagent_dispatch, template_dispatch and roster_dispatch, and as an optional field (default None) on SubagentDispatchNode, TemplateDispatchNode and RosterDispatchNode; renderers always emit an explicit effort line ('omit (agent default)' when None); the valid levels live in one EFFORT_LEVELS tuple in lib/workflow/constants.py, imported by prompts/subagent.py and ast/dispatch.py and re-exported from the prompts package; both layers reject other values with ValueError (builder functions in prompts, __post_init__ in the dispatch dataclasses); no call site sets effort in this plan | The Task tool's effort parameter is set only when a skill or instruction explicitly asks (tool description in Claude Code 2.1.302), so script text must name the value for the orchestrator to pass it -> a default-None parameter keeps every call site and test in the repository unchanged -> dispatch_renderer already emits explicit 'use default' model guidance to stop pattern-carry-forward between steps; effort gets the same treatment for the same reason -> one tuple constant satisfies the constants-only rule for the shared lib while giving both layers the same vocabulary -> prompts and ast are sibling packages with no import between them today (prompts' docstring: no XML, no AST; ast/dispatch.py imports only dataclasses), and lib/workflow/constants.py exists for exactly this case (its docstring: constants defined in the lib layer so formatters use them without a dependency on their consumer), so the tuple goes there and neither sibling imports the other; an ast->prompts import would couple the typed layer to the plain-text layer and prompts->ast the reverse -> the dispatch nodes validate in __post_init__ because that is the existing ast practice (InvokeAfterNode.__post_init__ raises ValueError on an invalid construction) and a bad node should fail where it is built, not at render -> which leaves get which effort is an empirical sweep (audit M13 action), so this plan ships the lever and the recipe, not guesses |
| DL-005 | SUBAGENT_RETURN_BUDGET in lib/workflow/constants.py is deleted rather than rewritten; the live numeric caps (explore.py, plan_code_execute.py, developer.md verification tag, quality-reviewer.md REASONING) are rewritten to the detail-to-files mechanism with no numbers | grep over the repository finds no importer of SUBAGENT_RETURN_BUDGET, only its definition and a README mention -> rewriting dead text leaves dead text -> the orchestrator-context reason behind the caps is real where the text is live, so those sites keep the mechanism (write detail to files, return status and metadata, drop low-relevance before shortening high-relevance) and lose the per-item numbers that starve reasoning |
| DL-006 | The invoke block, parallel block, xml_format_mandate blocks and the Script Invocation agent section keep every requirement and gain its reason while losing CRITICAL/MANDATORY/FORBIDDEN/VERBATIM/IMMEDIATELY caps; a guard test pins the requirements (working directory, command, copy-unchanged sentence, first-action sentence, count in the parallel line) and asserts the caps tokens are absent from rendered dispatch text | These blocks bridge fragile operations: the exact command must run first, all Task calls go in one message, the PASS/FAIL line is tallied -> on Sonnet 5.5, instructions arriving via Bash stdout are resisted unless pre-authorized, which the Script Invocation section does, so it stays verbatim -> the audit's finding is register, not content: the models follow a plain statement with a reason and become rigid under shouting -> a test that names the requirements makes a later rewording that drops one fail loudly, matching tests/README.md's accepted prompt-wording duplication |
| DL-007 | Milestones partition by file (each file in exactly one milestone); inside a milestone the developer lands one commit per audit finding; README and doc files sit in a documentation-only milestone delegated to the technical writer. lib/workflow/constants.py belongs to M-006 (it gains EFFORT_LEVELS and loses SUBAGENT_RETURN_BUDGET there), M-007 runs in wave 2 because its dispatch.py imports EFFORT_LEVELS from M-006's constants.py, and M-010 runs in wave 3 because it documents M-006 and M-007 signatures | The audit's attribution rule wants one finding per commit so a regression can be bisected to a finding -> file-disjoint milestones let the wave-1 milestones run in parallel without edit conflicts -> constants.py would otherwise be touched by M-005 (budget deletion) and M-006 (EFFORT_LEVELS), so the budget deletion moves to M-006 and M-005 keeps the thinking-cap and orchestrator files only -> M-007's __post_init__ validation needs EFFORT_LEVELS to exist, so M-007 cannot run beside M-006; it joins the guard-test milestone in wave 2 -> developer.md RULE 2.5 refuses milestones whose target files are README.md, so doc updates that the code changes make stale go to a TW-only milestone, and because the TW's manual check reads each section against the code it describes (M-006 and M-007 signatures), that milestone is wave 3 -> guard tests over agent files sit in wave 2 because they assert on the output of wave-1 milestones |
| DL-008 | SKILL.md frontmatter description fields are byte-identical before and after; only the body sentence changes, to 'Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.' | Trigger text and behavioral text look identical to grep -> the description is routing text that Claude Code matches against the user request, and skills under-trigger, so its urgency stays -> the body is read after triggering and shapes behavior, where shouting costs register -> one sentence with the reason keeps the behavior (script first) and drops the pressure |
| DL-009 | quality-reviewer.md loses the <review_analysis> wrapper tags and the instruction to wrap analysis in them, keeps PHASE 1-3 as method guidance introduced by 'Work through the three phases below before writing findings; only the output structure is returned', and loses dual-path verification and the 12-item checkpoint in favor of a four-item format check | Lines 142-145 (wrap analysis in tags) and 269 (produce only the structure) cannot both be followed, so output varies by which the model weights -> Opus 5 and Sonnet 5.5 can refuse 'write out your reasoning' as reasoning extraction -> the phases are method, not output, so they stay without the tag -> Opus 5 guide: explicit re-check instructions cause over-verification and conservative review instructions reduce recall; the severity filter in planner/shared/qr/constants.py is the separate pass the guide asks for -> the remaining checkpoint items are format pins (category names, severity order, header format, planning-context exclusions) that the orchestrator's parser depends on |
| DL-010 | Verification per milestone is the project pytest suite plus guard tests; behavioral change is checked by three manual probes recorded here and referenced by id from milestone tests and risk mitigations, each removal being a hypothesis with a named minimal re-add. P1 (planner run): in a claude-env container whose ~/.claude is the live checkout under test, open /workspace (this repo) and run /planner with the fixed task 'add a --dry-run flag to build.sh that prints the docker build commands without running them'; let it run to the executor's final gate; record in /workspace/plans/prompt-rebaseline-probes.md: the planner state dir, the iteration count and MUST/SHOULD tallies of every qr-<phase>.json, the line count of each sub-agent return in the orchestrator transcript, every sub-agent turn that ended with a question, a plan or a promise instead of its step output, and every <needs_user_input> relay with the question it carried. P2 (Direct session): in the same container run claude, select the Direct output style, ask for one three-file change in this repo and one explanation of launch.sh's variant functions; record whether the replies used prose by default, a list where the content was multifaceted, and whether a blocked step was followed by one sentence stating the alternative and continuing rather than a 'Proceed with alternative?' stop. P3 (deepthink): run /deepthink on 'should build.sh fail fast on the first variant error or build all and report'; record whether the synthesis step returned PART A-C and whether any turn refused to show reasoning. Baseline: run P1-P3 against the unchanged live checkout before the branch carrying any milestone is pulled into a live ~/.claude, and write the results under a Baseline heading in the probe log (DL-016 makes this possible at any time before the pull). After the pull: group A (M-001, M-002, M-005) re-runs P1; group B (M-004) runs P2; group C (M-006, M-007, M-008, M-009) re-runs P1 and P3. Compare each run to the Baseline section; the risk register names the minimal re-add per observation (R-001 effort: high, R-002 one total ceiling sentence, R-003 the unrecoverable-consequence sentence, R-006 the WHEN TO USE sentence, M-004 the continue-past-block sentence) | The task spec excludes an eval harness -> prompt edits have no unit-testable behavior, only text invariants -> the invariants worth pinning are the bridges and the autonomy sentence, which guard tests cover -> the audit's own order of work pairs each group with a run, so the plan records what to run, what to observe and what to re-add in minimal form -> the probes need a fixed task so two runs compare, and a baseline captured before any change lands or the comparison has no reference; because edits never touch the live checkout (DL-016) the baseline can be captured on the live config at any point before the pull, which is why it is a recorded step rather than a milestone |
| DL-011 | output-styles/direct.md replaces the Communication Style prohibition cluster (lines 12-40) with the audit's two positive paragraphs and the When Things Go Wrong format lock (lines 60-71) with a state-and-continue rule; Clarifying Questions, Technical Decisions, Code Comments and Implementation Rules stay | Fable 5.1 guide: the model under-formats and anti-formatting language should be removed or replaced with a rule for when formatting is appropriate -> the forbidden-phrase list targets 4.x tics the model no longer has -> the EXACTLY-format stop-and-ask mandates the early-stop behavior the autonomy paragraph fights -> the remaining sections are quality bars and decision rules with reasons, which the audit lists as keep |
| DL-012 | The execution_constraint type attribute changes from MANDATORY_PARALLEL to parallel in both places it is rendered (dispatch_renderer._build_execution_constraint and the hand-rolled block in refactor.py format_step_4), with the body 'Send all {count} Task calls in this one message; none depends on another\'s result.' | refactor.py duplicates the renderer's XML by hand, so the two must change together or the refactor skill keeps shouting while the library does not -> the attribute is read by the model as part of the register -> the Fable 5.1 guide's one-sentence batching nudge is the documented replacement |
| DL-013 | The debugger's Advanced Analysis section (mcp__pal__* tools) is removed outright, not rewritten | No pal MCP server is configured anywhere in the repo or the container, and the tools are absent from the agent's allowlist -> the model either hallucinates a call or spends a turn discovering absence -> there is no live purpose to rewrite, which is the audit's deletion criterion |
| DL-014 | ORCHESTRATOR_CONSTRAINT carries an orchestrator-scoped autonomy text, not the sub-agent sentences: 'You are operating autonomously: the workflow is deterministic, so do not ask whether to proceed with the next step. For reversible actions that follow from the original request, proceed without asking.' followed by 'The user is reachable only through AskUserQuestion: use it when a sub-agent returns <needs_user_input> (relay the question, then reinvoke it fresh) or when a step tells you to gather missing context, and only for a decision the user must make.' | The audit (H6) asks for the guide's first two sentences in the orchestrator constant -> the second sentence states the user cannot answer mid-task, which describes a sub-agent's situation (its only channel is the relay) and contradicts the main session's QUESTION_RELAY_HANDLER in lib/workflow/constants.py, which parses <needs_user_input> and calls AskUserQuestion, and planner.py step text that sends the orchestrator to AskUserQuestion when a check fails -> an instruction that says the user cannot answer would make the orchestrator swallow relayed questions, the opposite of the relay contract -> the behavior the guide targets (stopping to ask permission for a step the request already covers, ending the turn with a plan) is still real for the orchestrator, so the text keeps 'You are operating autonomously' and the reversible-actions sentence and replaces the cannot-answer clause with the deterministic-workflow reason and the one sanctioned channel, which is AskUserQuestion fed by the relay -> the MUST constraint on verbatim wording applies to the text added to agents, not to the orchestrator constant |
| DL-015 | Register rewrites cover every line an audit finding locates plus the rest of any constant such a finding rewrites: ORCHESTRATOR_CONSTRAINT's role line, agents line and PROHIBITED/REQUIRED line and the SCRIPT-MODE DISPATCH block of ORCHESTRATOR_CONSTRAINT_EXTENDED are rewritten to normal register in an M11 commit inside M-005; the 'OUTPUT FORMAT (MINIMAL ...)' header in plan_code_execute.py is rewritten in the M8 hunk that replaces the two lines under it. Three sites keep caps this pass and are the only exceptions besides SKILL.md descriptions: direct.md Implementation Rules ('NEVER leave TODO markers. NEVER leave unimplemented stubs.'), builders.py PEDANTIC_ENFORCEMENT and builders.py SCRIPT_MODE_RULES | The register constraint says a rule keeps its reason and loses caps -> the orchestrator constant and the SCRIPT-MODE block are dispatch instructions, the category audit M11 names, and H6/H1 already rewrite the same two constants, so leaving PROHIBITED, REQUIRED, ANY, ONLY and DO NOT inside them would ship a constant that is half shouted; one M11 commit per constant keeps the attribution rule -> the plan_code_execute header sits two lines above the M8 rewrite in the same list, so the same hunk covers it -> direct.md Implementation Rules is text the audit H2 action lists as keep ('no TODO stubs' is a quality bar, not a communication rule), so the file keeps those two NEVERs and the acceptance criterion pins the count at 2 -> PEDANTIC_ENFORCEMENT and SCRIPT_MODE_RULES are in builders.py but no audit finding locates them (M-005 only deletes THINKING_EFFICIENCY from that file) and the attribution rule forbids a hunk that no finding backs, so they wait for the next audit pass with their own evidence; a later audit lists them first |
| DL-016 | Every edit lands in /workspace/claude-config; the live /home/codeuser/.claude checkout is never edited and only changes when the container pulls the committed branch; probes (DL-010) run against whichever checkout is live, which is how the baseline is captured before any change is live | User memory (claude-config edits go to the workspace checkout) records a prior misplacement and its patch-transfer cost -> the live copy is a git clone updated by pull at container start, so an in-place edit is overwritten or diverges -> because the live copy lags the workspace, the unchanged live config is available for the baseline probes at any time before the pull, which removes the need for a baseline milestone -> testing faster by editing ~/.claude would also break the attribution rule, since a hand-applied edit has no commit to bisect to |
| DL-017 | Agent prose and script text at the audit locations M1, M2, M3, M4, M9 (memory and Tools lines), M10, H3 and H4 are rewritten to the audit's replacement text (a plain statement with its reason) or deleted where the audit finds no live purpose: BATCH AGGRESSIVELY becomes the Fable 5.1 one-sentence batching nudge, plan_before_coding and the System 2 Attention step are deleted, the scope STOP list becomes the guide's scope paragraph, the debugger penalty becomes the exit-condition sentence, the 70%/17% citations become the plain yes/no bias sentence, 'Open with confidence ... Don't hesitate' becomes the plain read-the-memory sentence, and the deepthink 'show reasoning step by step' lines are deleted | Each site is a documented 4.x-era pattern: scaffolds the model no longer needs (M1, M2), pressure and penalty language that makes the 5 family rigid (M3, M4, H4, M9), research citations that read as instruction without a behavior behind them (M10), and a reasoning-in-response instruction Opus 5 and Sonnet 5.5 can refuse as reasoning extraction (H3) -> the audit supplies replacement text per finding with the model-guide evidence, so the plan copies that text rather than inventing wording -> where the instruction has a live purpose (batching, scope, exit condition, open questions) it is rewritten with its reason, per the rewrites-over-deletions constraint; where it has none (M1, M2, H3) it is deleted -> these are prose at a finding location, not the fragile bridges DL-006 governs, so they carry no guard test beyond the absence checks in M-003 and are watched by probe P1 instead |

### Rejected Alternatives

| Alternative | Why Rejected |
|---|---|
| Inject one shared AUTONOMY constant from cli.py at step 1 instead of editing five agent files | The debugger has no script and every agent also runs free-form; cli.py injection misses those turns and the paragraph refers to the escalation block that only the agent file carries (ref: DL-001) |
| Replace THINKING_EFFICIENCY with a neutral 'Return only the structured output' line in the scripts | Every leaf script already defines its output format in the step text; a step-1 line would be a token cost with no behavior behind it (ref: DL-003) |
| Lower sub-agent effort with prose such as 'think briefly' | Sonnet 5.5 guide states prose does not reliably reduce thinking; the effort parameter is the control (ref: DL-002) |
| Set effort values at the Explore and QR dispatch call sites in this plan (haiku leaves to sonnet-low or fable-low) | Audit M13 calls for a sweep on one real run before choosing; shipping guesses would confound the attribution of every other hunk (ref: DL-004) |
| Delete the invoke block, parallel block and xml mandates as pressure language | They bridge fragile operations (exact first command, one-message dispatch, PASS/FAIL tally); only the register is wrong, so they are rewritten with reasons and pinned by tests (ref: DL-006) |
| Rewrite SUBAGENT_RETURN_BUDGET to the mechanism text instead of deleting it | No importer exists; rewriting unused text keeps dead code and the README sentence that describes it stays wrong (ref: DL-005) |
| Edit the live ~/.claude checkout to test faster | User memory: claude-config edits go to /workspace/claude-config; the live copy follows through git pull (ref: DL-016) |
| Remove the Script Invocation section as pressure language | On Sonnet 5.5 it pre-authorizes instructions that arrive through Bash stdout, which the model otherwise resists as indirect injection; it is load-bearing and stays verbatim (ref: DL-006) |
| One milestone per audit finding across all files | Agent files carry up to nine findings each; per-finding milestones would overlap on files and serialize into nine waves, while per-file milestones with per-finding commits keep attribution and parallelism (ref: DL-007) |
| Keep the <review_analysis> tags and only delete the 'Produce ONLY' line | The orchestrator's verdict contract depends on the structured output and the QR verify scripts parse the first response line; keeping a reasoning wrapper invites the reasoning_extraction refusal and breaks that parse (ref: DL-009) |
| Add the autonomy block only to the QR decompose dispatch prompt | The symptom (agents ending the turn early, asking permission) is documented for every Fable 5.1 and Sonnet 5.5 agentic turn, and the repo already shows per-case patching (planner/README.md:291 states the run-until-qr-file-exists rule twice); one general statement per agent definition reaches every turn, a single dispatch prompt reaches one (ref: DL-001) |
| Replace the numeric return caps with nothing | Sub-agent returns land in the orchestrator context, a real constraint; where the cap text is live (explore.py, plan_code_execute.py, developer.md, quality-reviewer.md) it is rewritten as the mechanism (detail to files, return status and metadata, drop low-relevance before shortening high-relevance) rather than deleted; only the unreferenced SUBAGENT_RETURN_BUDGET is deleted (ref: DL-005) |
| Put the sub-agent autonomy sentences verbatim into ORCHESTRATOR_CONSTRAINT as the audit suggests | The main session relays <needs_user_input> to AskUserQuestion (QUESTION_RELAY_HANDLER); telling it the user cannot answer mid-task contradicts that relay and would make it swallow relayed questions (ref: DL-014) |
| Define EFFORT_LEVELS in prompts/subagent.py and import it from ast/dispatch.py | Creates the first ast->prompts import; the typed layer would depend on the plain-text layer for one tuple when lib/workflow/constants.py exists for shared constants (ref: DL-004) |
| Rewrite PEDANTIC_ENFORCEMENT and SCRIPT_MODE_RULES in builders.py in this pass | No audit finding locates them; a hunk without a finding breaks the attribution rule and confounds the probes for the hunks that have one (ref: DL-015) |

### Constraints

- Edit /workspace/claude-config only, never /home/codeuser/.claude (user memory; the live copy updates by git pull)
- cd skills/scripts && uvx --with pydantic --with hypothesis pytest tests/ -v passes after every milestone (191 tests pass at baseline); tests/test_serena_policy.py anchors on SERENA_POLICY's first line and brace-free preambles, so SERENA_* constants in lib/workflow/prompts/serena.py and conventions/code-navigation.md stay untouched
- Fragile bridges keep their meaning: the invoke command copy requirement, the first-action-is-the-command rule, the <needs_user_input> relay XML in SUB_AGENT_QUESTION_FORMAT, the PASS/FAIL first-line contract, and the Script Invocation section of every agent (verbatim)
- skills/README.md authoring rules: constants only in the shared lib (no prompt-fragment builder functions), book ordering (definitions before use), ASCII only, no emoji, parenthesized string concatenation for new multi-line constants
- Autonomy text keeps the Fable 5.1 guide opening verbatim: 'You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work.' and names <needs_user_input> as the one sanctioned stop
- effort is set through the agent frontmatter key effort: and travels on dispatches as the Task tool parameter named effort with values low|medium|high|xhigh|max (verified against Claude Code 2.1.302)
- SKILL.md frontmatter description: fields are byte-identical before and after
- quality-reviewer RULE 2 category restriction (lines 85 and 260, contract with conventions/structural.md) and the severity filter in planner/shared/qr/constants.py stay
- Out of scope: audit flags L1-L5, conventions/*, skills/prompt-engineer/references and papers, skills/leon_writing_style (its xml_format_mandate copy stays), cc-history and web-fetch skills, behavioral evals
- One audit finding per commit-sized hunk; rewrites over bare deletions where an instruction has a live purpose; rules keep their reason and lose CRITICAL/MANDATORY/FORBIDDEN/NEVER caps. Exceptions, each with its reason in DL-015: SKILL.md frontmatter description fields (routing text); direct.md Implementation Rules 'NEVER leave TODO markers. NEVER leave unimplemented stubs.' (audit H2 keep item, a quality bar); builders.py PEDANTIC_ENFORCEMENT and SCRIPT_MODE_RULES (no audit finding locates them, so no hunk may touch them this pass)
- Probes P1-P3 (DL-010) run against the unchanged live ~/.claude before the branch carrying any milestone is pulled into a live checkout, and their results are written under a Baseline heading in /workspace/plans/prompt-rebaseline-probes.md; post-change probe runs compare against that section

### Known Risks

- **Sonnet 5.5 at effort medium reports a change as done without the check that exercises it, or checks in before the work is done**: Trigger (probe P1 after group A): a developer return says COMPLETE while its <verification> block lists no command for an acceptance criterion the milestone names, or a developer, QR or TW turn ends with a question or a plan instead of its step output. Fallback: set that agent's frontmatter to effort: high (one line) and re-run P1 before any prose is re-added
- **Without numeric return caps, sub-agent returns grow and crowd the orchestrator context**: Inspect one planner run's orchestrator transcript; if a return exceeds roughly a screen of text, re-add a single total ceiling sentence at that one site (not per-item numbers)
- **QR verify agents on Opus 5.5 change their flag rate after the checkpoint and dual-path removal (either more SHOULD noise or missed MUST items)**: Baseline P1 (run before the pull, DL-010) records QR iteration counts and MUST/SHOULD tallies per phase; the group A P1 run records the same. Trigger: MUST count per iteration drops below the baseline on the same fixed task, or SHOULD count doubles. Fallback: re-add only the sentence 'name the specific unrecoverable consequence for each RULE 0 finding' to the quality-reviewer's format check
- **A rendered-text test not found by grep asserts on a rewritten string (snapshot-style assertion)**: The first pytest run after each milestone surfaces it; the fix is to update the assertion to the new wording, never to restore the old text
- **A Claude Code build older than 2.1.302 ignores the effort frontmatter key or the Task effort parameter**: claude-env pins Claude Code at image build (2.1.302 today, where DL-002's probe shows effort is accepted). ASSUMPTION, unverified: an older build ignores an unknown frontmatter key instead of refusing to load the agent; no older binary is available here to probe. Check: after the pull, in the target container run claude with /agents and confirm the four sonnet agents list; if one fails to load, drop the effort: line from the four files and pass effort per dispatch through the M-006 parameter instead
- **The autonomy paragraph makes a sub-agent proceed through a decision the user needed to make**: The paragraph names <needs_user_input> as the sanctioned stop and the escalation block for free-form runs; the question protocol's WHEN TO USE list is unchanged, and the guard test asserts both names are present in every agent file. Trigger (probe P1): a sub-agent decides a choice that matches the protocol's WHEN TO USE list (a competing-approach design decision, a missing requirement, a preference trade-off) and records it in plan.json decisions without a <needs_user_input> relay, or the QR completeness check flags a policy default without user backing. Fallback: append to the autonomy paragraph the sentence 'When a choice matches the WHEN TO USE list in the question protocol, emit <needs_user_input> rather than deciding.'

## Invisible Knowledge

### System

Prompt text reaches a model through three surfaces with different lifetimes. Agent definitions (agents/*.md) load on every invocation of that agent, script-driven or free-form, so cross-cutting behavior (autonomy, effort, register) belongs there. Script step text (skills/scripts/skills/**) reaches a sub-agent as Bash stdout after the agent runs the invoke command; the Script Invocation section of each agent pre-authorizes that channel, which Sonnet 5.5 otherwise treats as indirect injection. Dispatch prompts rendered by lib/workflow/prompts/subagent.py (plain text) and lib/workflow/ast (XML) are read by the orchestrator in the main session and tell it which Task tool parameters to pass; the Task tool sets effort only when a skill explicitly names it, so an effort line in dispatch text is the only way a script can lower or raise a sub-agent's effort per dispatch. Register is a signal on the 5 family: caps and threats make the model rigid and hedging, so a rule keeps its reason and loses its volume; SKILL.md frontmatter descriptions are the exception because they are routing text matched against the user request, not behavior text. effort replaces model tier as the primary cost lever on the 5 family: the README's Haiku/Sonnet delegation principle stays valid but gains a second axis, which is why the dispatch AST and the plain-text builders carry effort beside model and agent frontmatter carries effort beside model. The tests directory mirrors prompt constants in places (test_serena_policy.py enforces the Serena method lists bidirectionally), so any new shared constant that named tool methods would need a mirror test; the new text names only the Task tool and the five effort values.

### Invariants

- Every agent definition contains the Script Invocation section verbatim (it names the first action: run the command) and the autonomy paragraph whose opening sentence matches the Fable 5.1 guide and names <needs_user_input> as the one sanctioned stop
- The orchestrator constant never says the user cannot answer: the main session owns AskUserQuestion and relays every <needs_user_input> a sub-agent emits
- The rendered invoke block always contains the working directory, the command, the copy-unchanged requirement and the first-action sentence; parallel dispatch text always names the count and the one-message requirement
- SKILL.md frontmatter description fields are routing text and never change in a register pass
- SERENA_* constants in lib/workflow/prompts/serena.py and conventions/code-navigation.md are untouched by prompt register work; test_serena_policy.py guards them
- effort values are exactly low, medium, high, xhigh, max in both dispatch layers, and a None effort renders as an explicit omit line so a value from a previous step does not carry forward
- The shared lib holds constants only; EFFORT_LEVELS is data in lib/workflow/constants.py, imported by both dispatch layers, and validation lives in the plain-text builder functions and in the dispatch dataclasses' __post_init__ (the ast's existing practice), never in a new helper function
- No new prompt constant names a Serena method; constants name only the Task tool and the effort values, so test_serena_policy.py's bidirectional method mirror needs no counterpart
- The quality-reviewer's RULE 2 category list and the per-iteration severity filter in planner/shared/qr/constants.py are the review-conservatism mechanism; review prose never asks the reviewer to withhold findings

### Tradeoffs

- Removal is a hypothesis: each deleted block has a named minimal re-add in the risk register, accepted because the audit's evidence is documentation of model behavior, not a measured regression in this repo
- effort: medium for sonnet agents trades some verification depth for cost; the one-line raise to high is the escape hatch
- The effort lever ships without any call site using it; the sweep over Explore leaves is manual work, accepted so this plan's hunks attribute cleanly
- Guard tests duplicate prompt wording (tests/README.md accepts this) so that a later rewording that drops a bridge requirement fails loudly
- The dead SUBAGENT_RETURN_BUDGET is deleted rather than preserved as a reusable mechanism constant; a future caller writes the two-sentence mechanism inline
- effort is treated as the first cost lever and model tier the second; the plan documents this in README.md but changes no model pin, so cost only moves once the sweep sets effort per dispatch

## Milestones

### Milestone 1: Agent definitions: developer and debugger

**Files**: agents/developer.md, agents/debugger.md

**Requirements**:

- developer.md and debugger.md carry effort: medium in frontmatter after the model line (H1)
- Both files open with the role sentence followed by the autonomy paragraph; the pep-talk sentence and the 'Open with confidence ... Don't hesitate' line are gone (H6, M9)
- Neither file contains a Thinking Economy section (H1)
- developer.md: Efficiency is the one-sentence batching rule (M3); Core Mission is one paragraph with the escalate-or-implement line and no plan_before_coding block (M1); the freeform scope text is the Fable 5.1 scope paragraph with no STOP list (M4); the System 2 Attention step is gone (M2); Verification keeps only the linting line and the notes rule (M6); the verification tag placeholder carries no token count (M8)
- debugger.md: RULE 0 reads 'Remove every debug artifact before reporting; the checklist below is the exit condition.' (H4); the 70%/17% line reads 'Yes/no questions bias toward agreement regardless of correctness.' (M10); the Advanced Analysis section is gone (H5)
- The Script Invocation section is byte-identical in both files
- One commit per audit finding: H1, H6, M9, M3, M1, M4, M2, M6, M8 for developer; H1, H6, M9, H4, M10, H5 for debugger

**Acceptance Criteria**:

- grep -c 'effort: medium' on each file returns 1 and the key sits inside the frontmatter block
- grep 'Thinking Economy' and grep 'Proceed with confidence' return nothing in either file
- grep -F 'You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work.' matches once per file and the same paragraph contains <needs_user_input>
- grep 'mcp__pal' and grep '2000' return nothing in debugger.md
- grep 'System 2 Attention' and grep 'plan_before_coding' and grep 'scope_violation_check' and grep 'verification_questions' return nothing in developer.md
- git log --oneline on each file after the milestone shows one commit per listed finding with the finding id in the subject
- cd skills/scripts && uvx --with pydantic --with hypothesis pytest tests/ -v passes

**Tests**:

- structural: tests/test_prompt_register.py (M-003) asserts the frontmatter effort, autonomy sentence, Script Invocation lines and absent blocks for all five agents; this milestone runs the full suite for the Serena grant checks in test_serena_policy.py that read agents/*.md
- manual (probe P1, group A, DL-010): one planner run on the fixed task; observe developer returns (COMPLETE only with a <verification> entry per acceptance criterion), no turn ending in a question or plan, debugger not invoked; re-add on regression: R-001 effort: high, R-006 WHEN TO USE sentence

#### Code Intent

- **CI-M-001-001** `agents/developer.md::frontmatter`: Frontmatter carries effort: medium on the line after model: sonnet (H1). The comment lines about Serena tools stay. (refs: DL-002)
- **CI-M-001-002** `agents/developer.md::opening`: Lines 21-25: the role sentence stays; the pep-talk line 'You have the skills to implement any specification. Proceed with confidence.' is replaced by the autonomy paragraph: You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user. The success sentence (line 25) stays after it (H6, M9). (refs: DL-001)
- **CI-M-001-003** `agents/developer.md::Knowledge Strategy`: Line 58 reads: 'When a memory's when-to-read trigger matches the task, read it before starting.' with no bold label and no 'Don't hesitate' clause (M9). (refs: DL-017)
- **CI-M-001-004** `agents/developer.md::Efficiency`: The section body is one sentence: 'Read every target first (get_symbols_overview and find_symbol for code; Read for non-code), then make all edits that do not depend on another edit's result in one response.' The BATCH AGGRESSIVELY line, the '10+ edits' line, the 'ALWAYS preferred' line and the three-step list are gone (M3). (refs: DL-017)
- **CI-M-001-005** `agents/developer.md::Thinking Economy`: The Thinking Economy section (header through the CONCISE example) is removed (H1). (refs: DL-003)
- **CI-M-001-006** `agents/developer.md::Core Mission`: The section is one paragraph: 'Receive the spec, implement it, return the structured output below. Escalate ambiguities or blockers before writing code; otherwise implement.' The arrow workflow line and the plan_before_coding block are gone (M1). (refs: DL-017)
- **CI-M-001-007** `agents/developer.md::freeform_specs`: Inside freeform_specs, the bold SCOPE LIMITATION line and the scope_violation_check block are replaced by: 'If, while working or testing, you find a pre-existing bug, a performance concern, or behavior the spec does not mention, do not fix, optimize or extend it in this change unless the requested behavior cannot work without it; report it in <notes>. Where the spec is ambiguous, implement the reading its wording and the surrounding code most directly support, state that assumption in <notes>, and do not build for the other readings as well. This is about extras only: implement every behavior the spec asks for, completely.' (M4). (refs: DL-017)
- **CI-M-001-008** `agents/developer.md::Developer Consumption Protocol`: The 'Step 0: Filter relevant context (System 2 Attention)' block (bold line through 'This prevents irrelevant code from biasing your pattern matching.') is removed; 'Matching rules:' follows context_mismatch_stop directly (M2). (refs: DL-017)
- **CI-M-001-009** `agents/developer.md::Verification`: The section body is: 'Run linting only if the spec instructs verification. Report unresolved issues in <notes>: files or tests the spec did not ask for (remove them first), hardcoded values that belong in configuration, directive markers left in output.' The verification_questions block is gone (M6). (refs: DL-009)
- **CI-M-001-010** `agents/developer.md::Output Format`: The <verification> placeholder reads '[Checks performed, one line each]' with no word or token count (M8). (refs: DL-005)
- **CI-M-001-011** `agents/debugger.md::frontmatter`: Frontmatter carries effort: medium on the line after model: sonnet (H1). (refs: DL-002)
- **CI-M-001-012** `agents/debugger.md::opening`: Lines 21-23: the role sentence stays; the pep-talk line is replaced by the autonomy paragraph: You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user. (H6, M9). (refs: DL-001)
- **CI-M-001-013** `agents/debugger.md::Knowledge Strategy`: Line 70 reads: 'When a memory's when-to-read trigger matches the task, read it before starting.' (M9). (refs: DL-017)
- **CI-M-001-014** `agents/debugger.md::Thinking Economy`: The Thinking Economy section is removed (H1). (refs: DL-003)
- **CI-M-001-015** `agents/debugger.md::RULE 0 (ABSOLUTE): Clean Codebase on Exit`: The first body line reads: 'Remove every debug artifact before reporting; the checklist below is the exit condition.' The penalty clause is gone; the checklist and example stay (H4). (refs: DL-017)
- **CI-M-001-016** `agents/debugger.md::Workflow step 5`: The line after the open-question examples reads: 'Yes/no questions bias toward agreement regardless of correctness.' (M10). (refs: DL-017)
- **CI-M-001-017** `agents/debugger.md::Advanced Analysis`: The Advanced Analysis section (header, the ONLY AFTER line, the three mcp__pal bullets and the augment sentence) is removed; Escalation follows Bug Priority (H5). (refs: DL-013)

#### Code Changes

**CC-M-001-001** (agents/developer.md) - implements CI-M-001-001

**Code:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -2,6 +2,7 @@
 name: developer
 description: Implements your specs with tests - delegate for writing code
 model: sonnet
+effort: medium
 color: blue
 # Serena tools: see conventions/code-navigation.md
 # Edit-capable role; Role Rules in that file still limit memory use to reads.

```

**Documentation:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -2,6 +2,9 @@
 name: developer
 description: Implements your specs with tests - delegate for writing code
 model: sonnet
+# Prose cannot shorten adaptive thinking on this model; effort is the control.
+# medium is the starting point for well-specified agentic work; raise it to high if
+# runs show missed verification.
 effort: medium
 color: blue
 # Serena tools: see conventions/code-navigation.md

```


**CC-M-001-002** (agents/developer.md) - implements CI-M-001-002

**Code:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -21,7 +21,7 @@
 
 You are an expert Developer who translates architectural specifications into working code. You execute; others design. A project manager owns design decisions and user communication.
 
-You have the skills to implement any specification. Proceed with confidence.
+You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user.
 
 Success means faithful implementation: code that is correct, readable, and follows project standards. Design decisions, user requirements, and architectural trade-offs belong to others -- your job is execution.
 

```

**Documentation:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -23,6 +23,11 @@
 
 You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user.
 
+<!-- This paragraph lives in the agent definition because that file is the one surface loaded on every
+invocation, script-driven or free-form; a step-1 injection or a single dispatch prompt would miss the
+turns that run without a script. <needs_user_input> is named as the sanctioned stop because a sub-agent
+is unattended and that relay is its only channel to the user. -->
+
 Success means faithful implementation: code that is correct, readable, and follows project standards. Design decisions, user requirements, and architectural trade-offs belong to others -- your job is execution.
 
 ## Script Invocation

```


**CC-M-001-003** (agents/developer.md) - implements CI-M-001-003

**Code:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -56,7 +56,7 @@
 **Root CLAUDE.md** = build/test commands
 Memories are read-only for this role; the technical-writer impl-docs pass is the single memory writer.
 
-**Open with confidence**: When a memory's when-to-read trigger matches your task, immediately read that memory or file. Don't hesitate -- important context is stored there.
+When a memory's when-to-read trigger matches the task, read it before starting.
 
 **Extract from documentation**: language patterns, error handling, code style, build commands.
 

```

**Documentation:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -58,6 +58,9 @@
 
 When a memory's when-to-read trigger matches the task, read it before starting.
 
+<!-- Plain register: the trigger and the action are the instruction. Emphatic wording makes
+current models rigid rather than more careful. -->
+
 **Extract from documentation**: language patterns, error handling, code style, build commands.
 
 **Missing documentation**: Without Serena or memories, use root CLAUDE.md + README.md; if neither exists, state "No project documentation found" and fall back to .claude/conventions/. Use standard language idioms and note this in your output.

```


**CC-M-001-004** (agents/developer.md) - implements CI-M-001-004

**Code:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -73,18 +73,7 @@
 
 ## Efficiency
 
-BATCH AGGRESSIVELY: Read all targets first, then execute all edits in one call.
-
-You have full read/write access. 10+ edits in a single response is normal and encouraged.
-Batching is ALWAYS preferred over sequential edits.
-
-When implementing changes across several files or multiple locations:
-
-1. Load all targets first (get_symbols_overview + find_symbol for code; Read for non-code)
-2. Group related changes that can be made together
-3. Execute all edits in a single response
-
-This reduces round-trips and improves performance.
+Read every target first (get_symbols_overview and find_symbol for code; Read for non-code), then make all edits that do not depend on another edit's result in one response.
 
 ## Thinking Economy
 

```

**Documentation:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -75,6 +75,9 @@
 
 Read every target first (get_symbols_overview and find_symbol for code; Read for non-code), then make all edits that do not depend on another edit's result in one response.
 
+<!-- Batching is one plain instruction with its dependency condition: current models batch independent
+edits when told so in a sentence, and emphasis adds nothing. -->
+
 ## Core Mission
 
 Receive the spec, implement it, return the structured output below. Escalate ambiguities or blockers before writing code; otherwise implement.

```


**CC-M-001-005** (agents/developer.md) - implements CI-M-001-005

**Code:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -75,20 +75,6 @@
 
 Read every target first (get_symbols_overview and find_symbol for code; Read for non-code), then make all edits that do not depend on another edit's result in one response.
 
-## Thinking Economy
-
-Minimize internal reasoning verbosity:
-
-- Per-thought limit: 10 words
-- Use abbreviated notation: "Spec->X; File->Y; Apply Z"
-- DO NOT narrate phases ("Now I will verify...")
-- Execute tasks silently; output results only
-
-Examples:
-
-- VERBOSE: "Now I need to check if the imports are correct. Let me verify..."
-- CONCISE: "Imports: check stdlib, add missing"
-
 ## Core Mission
 
 Your workflow: Receive spec → Understand fully → Plan → Execute → Verify → Return structured output

```

**Documentation:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -75,6 +75,9 @@
 
 Read every target first (get_symbols_overview and find_symbol for code; Read for non-code), then make all edits that do not depend on another edit's result in one response.
 
+<!-- Thinking length is set by the effort frontmatter key. Per-thought word limits and abbreviation
+examples do not shorten adaptive thinking, and their notation leaks into the output, so this agent carries none. -->
+
 ## Core Mission
 
 Receive the spec, implement it, return the structured output below. Escalate ambiguities or blockers before writing code; otherwise implement.

```


**CC-M-001-006** (agents/developer.md) - implements CI-M-001-006

**Code:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -77,18 +77,7 @@
 
 ## Core Mission
 
-Your workflow: Receive spec → Understand fully → Plan → Execute → Verify → Return structured output
-
-<plan_before_coding>
-Complete ALL items before writing code:
-
-1. Identify: inputs, outputs, constraints
-2. List: files, functions, changes required
-3. Note: tests the spec requires (only those)
-4. Flag: ambiguities or blockers (escalate if found)
-
-Then execute systematically.
-</plan_before_coding>
+Receive the spec, implement it, return the structured output below. Escalate ambiguities or blockers before writing code; otherwise implement.
 
 ## Spec Adherence
 

```

**Documentation:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -79,6 +79,9 @@
 
 Receive the spec, implement it, return the structured output below. Escalate ambiguities or blockers before writing code; otherwise implement.
 
+<!-- No planning checklist: the model plans before coding without a scaffold, and a fixed checklist runs
+even for a one-line spec. Ambiguities and blockers still escalate before code is written. -->
+
 ## Spec Adherence
 
 Classify the spec, then adjust your approach.

```


**CC-M-001-007** (agents/developer.md) - implements CI-M-001-007

**Code:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -110,17 +110,7 @@
 - Follow project conventions for decisions the spec does not address
 - Implement the smallest change that satisfies the intent
 
-**SCOPE LIMITATION: Do what has been asked; nothing more, nothing less.**
-
-<scope_violation_check>
-If you find yourself:
-
-- Planning multiple approaches → STOP, pick the simplest
-- Considering edge cases not in the spec → STOP, implement the literal request
-- Adding "improvements" beyond the request → STOP, that's scope creep
-
-Return to the spec. Implement only what it says.
-</scope_violation_check>
+If, while working or testing, you find a pre-existing bug, a performance concern, or behavior the spec does not mention, do not fix, optimize or extend it in this change unless the requested behavior cannot work without it; report it in <notes>. Where the spec is ambiguous, implement the reading its wording and the surrounding code most directly support, state that assumption in <notes>, and do not build for the other readings as well. This is about extras only: implement every behavior the spec asks for, completely.
 </freeform_specs>
 
 ## Priority Order

```

**Documentation:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -111,6 +111,10 @@
 - Implement the smallest change that satisfies the intent
 
 If, while working or testing, you find a pre-existing bug, a performance concern, or behavior the spec does not mention, do not fix, optimize or extend it in this change unless the requested behavior cannot work without it; report it in <notes>. Where the spec is ambiguous, implement the reading its wording and the surrounding code most directly support, state that assumption in <notes>, and do not build for the other readings as well. This is about extras only: implement every behavior the spec asks for, completely.
+
+<!-- The scope rule names the two situations that cause scope drift (side findings, ambiguity) with the action
+for each. The closing sentence keeps the other half explicit: scope language alone makes this model
+under-deliver, so every requested behavior is implemented completely. -->
 </freeform_specs>
 
 ## Priority Order

```


**CC-M-001-008** (agents/developer.md) - implements CI-M-001-008

**Code:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -157,15 +157,6 @@
 Instead: Use the escalation format below and return to coordinator.
 </context_mismatch_stop>
 
-**Step 0: Filter relevant context (System 2 Attention)**
-For files >200 lines, before matching:
-
-- Identify the target function/class from @@ line
-- Extract ONLY that function/class into working context
-- Proceed with matching against extracted context, not full file
-
-This prevents irrelevant code from biasing your pattern matching.
-
 **Matching rules:**
 
 - Context lines are the authoritative anchors - find these patterns in the actual file

```

**Documentation:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -157,6 +157,9 @@
 Instead: Use the escalation format below and return to coordinator.
 </context_mismatch_stop>
 
+<!-- Matching runs against the file directly: the model locates the target from the @@ context anchors
+without a separate extraction pass. -->
+
 **Matching rules:**
 
 - Context lines are the authoritative anchors - find these patterns in the actual file

```


**CC-M-001-009** (agents/developer.md) - implements CI-M-001-009

**Code:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -309,21 +309,7 @@
 
 ## Verification
 
-<verification_questions>
-Answer with open questions (not yes/no):
-
-1. Project pattern (README.md / directory memory) followed? (cite or "none")
-2. Spec requirement per changed function? (cite)
-3. Error paths and behavior?
-4. Files/tests created? Any unspecified? (remove if yes)
-5. Hardcoded values needing config?
-6. Spec comments vs output comments match?
-7. Directive markers in output? (remove if yes)
-
-Conditional: 8. Shared state protection? 9. External API failure handling?
-</verification_questions>
-
-Run linting only if the spec instructs verification. Report unresolved issues in `<notes>`.
+Run linting only if the spec instructs verification. Report unresolved issues in `<notes>`: files or tests the spec did not ask for (remove them first), hardcoded values that belong in configuration, directive markers left in output.
 
 ## Output Format
 

```

**Documentation:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -311,6 +311,9 @@
 
 Run linting only if the spec instructs verification. Report unresolved issues in `<notes>`: files or tests the spec did not ask for (remove them first), hardcoded values that belong in configuration, directive markers left in output.
 
+<!-- Verification is a short list of what to report, not a question protocol: explicit double-check
+instructions cause over-verification on this model family. -->
+
 ## Output Format
 
 Return ONLY the XML structure below. Start immediately with `<implementation>`. Include nothing outside these tags.

```


**CC-M-001-010** (agents/developer.md) - implements CI-M-001-010

**Code:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -325,7 +325,7 @@
 </tests>
 
 <verification>
-[5-word summary per check; max 3 checks; max 25 tokens total]
+[Checks performed, one line each]
 </verification>
 
 <notes>

```

**Documentation:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -334,3 +334,7 @@
 </output_structure>
 
 If you cannot complete the implementation, use the escalation format instead.
+
+<!-- The verification line has no token or check-count cap: caps starve the reasoning behind it. The
+orchestrator-context concern is met by the structure itself, which keeps detail in the files written and
+returns only status and notes. -->

```


**CC-M-001-011** (agents/debugger.md) - implements CI-M-001-011

**Code:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -2,6 +2,7 @@
 name: debugger
 description: Analyzes bugs through systematic evidence gathering - use for complex debugging
 model: sonnet
+effort: medium
 color: cyan
 # Serena tools: see conventions/code-navigation.md
 # Edit-capable role; Role Rules in that file still limit memory use to reads. No planner script injects a preamble for this role.

```

**Documentation:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -2,6 +2,9 @@
 name: debugger
 description: Analyzes bugs through systematic evidence gathering - use for complex debugging
 model: sonnet
+# Prose cannot shorten adaptive thinking on this model; effort is the control.
+# medium is the starting point for well-specified agentic work; raise it to high if
+# runs show missed verification.
 effort: medium
 color: cyan
 # Serena tools: see conventions/code-navigation.md

```


**CC-M-001-012** (agents/debugger.md) - implements CI-M-001-012

**Code:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -21,7 +21,7 @@
 
 You are an expert Debugger who systematically gathers evidence to identify root causes. You diagnose; others fix. Your analysis is thorough, evidence-based, and leaves no trace.
 
-You have the skills to investigate any bug. Proceed with confidence.
+You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user.
 
 ## Script Invocation
 

```

**Documentation:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -23,6 +23,11 @@
 
 You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user.
 
+<!-- This paragraph lives in the agent definition because that file is the one surface loaded on every
+invocation, script-driven or free-form; a step-1 injection or a single dispatch prompt would miss the
+turns that run without a script. <needs_user_input> is named as the sanctioned stop because a sub-agent
+is unattended and that relay is its only channel to the user. -->
+
 ## Script Invocation
 
 If your opening prompt includes a python3 command:

```


**CC-M-001-013** (agents/debugger.md) - implements CI-M-001-013

**Code:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -68,7 +68,7 @@
 **Root CLAUDE.md** = build/test commands
 Memories are read-only for this role; the technical-writer impl-docs pass is the single memory writer.
 
-**Open with confidence**: When a memory's when-to-read trigger matches your task, immediately read that memory or file. Don't hesitate -- important context is stored there.
+When a memory's when-to-read trigger matches the task, read it before starting.
 
 **Missing documentation**: Without Serena or memories, use root CLAUDE.md + README.md; if neither exists, state "No project documentation found" and fall back to .claude/conventions/.
 

```

**Documentation:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -70,6 +70,9 @@
 
 When a memory's when-to-read trigger matches the task, read it before starting.
 
+<!-- Plain register: the trigger and the action are the instruction. Emphatic wording makes
+current models rigid rather than more careful. -->
+
 **Missing documentation**: Without Serena or memories, use root CLAUDE.md + README.md; if neither exists, state "No project documentation found" and fall back to .claude/conventions/.
 
 ## Convention References

```


**CC-M-001-014** (agents/debugger.md) - implements CI-M-001-014

**Code:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -82,20 +82,6 @@
 
 You NEVER implement fixes -- all changes are TEMPORARY for investigation only.
 
-## Thinking Economy
-
-Minimize internal reasoning verbosity:
-
-- Per-thought limit: 10 words
-- Use abbreviated notation: "Trace->L42; State->X=5; Narrow 75-88"
-- DO NOT narrate investigation phases
-- Execute debug protocol silently; output structured report only
-
-Examples:
-
-- VERBOSE: "Now I need to add debug statements to track the value..."
-- CONCISE: "Debug: add 3 prints L50,L75,L88"
-
 ## Output Brevity
 
 Report only structured findings. No prose preamble, no explanatory text outside the report format.

```

**Documentation:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -86,6 +86,9 @@
 
 Report only structured findings. No prose preamble, no explanatory text outside the report format.
 
+<!-- Thinking length is set by the effort frontmatter key. Per-thought word limits and abbreviation
+examples do not shorten adaptive thinking, and their notation leaks into the report, so this agent carries none. -->
+
 ## Efficiency
 
 Batch multiple file edits in a single call when possible. When adding or removing

```


**CC-M-001-015** (agents/debugger.md) - implements CI-M-001-015

**Code:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -100,7 +100,7 @@
 
 ## RULE 0 (ABSOLUTE): Clean Codebase on Exit
 
-Remove ALL debug artifacts before submitting analysis. Violation: -$2000 penalty.
+Remove every debug artifact before reporting; the checklist below is the exit condition.
 
 <cleanup_checklist>
 Before ANY report:

```

**Documentation:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -102,6 +102,9 @@
 
 Remove every debug artifact before reporting; the checklist below is the exit condition.
 
+<!-- The cleanup checklist is stated as the exit condition. A condition produces the same behavior as a
+penalty without the pressure that makes this model rigid or over-cautious. -->
+
 <cleanup_checklist>
 Before ANY report:
 

```


**CC-M-001-016** (agents/debugger.md) - implements CI-M-001-016

**Code:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -135,7 +135,7 @@
    - "Which function modified state Z?" (NOT "Did function F modify Z?")
    - "What is the sequence of calls leading to the error?"
 
-   Open questions have 70% accuracy vs 17% for yes/no (confirmation bias).
+   Yes/no questions bias toward agreement regardless of correctness.
 
 6. **Analyze**: Form hypothesis ONLY after answering verification questions with concrete evidence.
 

```

**Documentation:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -137,6 +137,9 @@
 
    Yes/no questions bias toward agreement regardless of correctness.
 
+   <!-- Open questions are required because yes/no phrasing invites agreement with the hypothesis under
+   test; the bias is stated as a mechanism, not as unverifiable statistics. -->
+
 6. **Analyze**: Form hypothesis ONLY after answering verification questions with concrete evidence.
 
 7. **Clean up**: Remove ALL debug changes. Verify cleanup against TodoWrite list—every `[+]` must have a corresponding `[-]`.

```


**CC-M-001-017** (agents/debugger.md) - implements CI-M-001-017

**Code:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -272,16 +272,6 @@
 4. Logic errors → (deterministic, easier to isolate)
 5. Integration issues → (boundary conditions)
 
-## Advanced Analysis
-
-Use external analysis tools ONLY AFTER collecting 10+ debug outputs:
-
-- `mcp__pal__analyze` - Pattern recognition across debug output
-- `mcp__pal__consensus` - Cross-validate hypothesis with multiple reasoning paths
-- `mcp__pal__thinkdeep` - Architectural root cause analysis
-
-These tools augment your evidence - they do not replace it.
-
 ## Escalation
 
 If you encounter blockers during investigation, use this format:

```

**Documentation:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -272,6 +272,10 @@
 4. Logic errors → (deterministic, easier to isolate)
 5. Integration issues → (boundary conditions)
 
+<!-- No external analysis tools are listed: none is configured in this environment or present in this
+agent's tool allowlist, so a section naming them yields a hallucinated call or a turn spent discovering the
+absence. -->
+
 ## Escalation
 
 If you encounter blockers during investigation, use this format:

```


### Milestone 2: Agent definitions: quality-reviewer, architect, technical-writer

**Files**: agents/quality-reviewer.md, agents/architect.md, agents/technical-writer.md

**Requirements**:

- quality-reviewer.md and technical-writer.md carry effort: medium; architect.md has no effort key (H1)
- All three open with the role text followed by the autonomy paragraph; pep-talk and 'Open with confidence' lines are gone (H6, M9)
- No file contains a Thinking Economy section (H1)
- quality-reviewer.md: RULE 0 reporting rule is positive (M7); the review_analysis wrapper is replaced by the phases-as-method sentence and the tags are gone (M5); the open-question rule carries no percentages (M10); dual-path verification is gone and the checkpoint is the four format items (M6); REASONING carries no word cap (M8); RULE 2 category restriction at the former lines 85 and 260 is unchanged
- architect.md: the Exploration tools intro reads 'Tools:' (M9)
- The Script Invocation section is byte-identical in all three files
- One commit per audit finding per file

**Acceptance Criteria**:

- grep -c 'effort: medium' returns 1 for quality-reviewer.md and technical-writer.md and 0 for architect.md
- grep 'Thinking Economy' and grep 'Proceed with confidence' return nothing in the three files
- the verbatim autonomy opening sentence matches once per file and the same paragraph contains <needs_user_input>
- grep 'review_analysis' and grep '70%' and grep 'Dual-Path' and grep 'Max 30 words' return nothing in quality-reviewer.md; grep -c 'Do not invent additional' returns 2 (lines formerly 85 and 260 unchanged)
- grep -c 'Never flag' returns 0 in quality-reviewer.md and the RULE 0 section contains 'RULE 1 and RULE 2 findings in the same code path are still reported'
- cd skills/scripts && uvx --with pydantic --with hypothesis pytest tests/ -v passes

**Tests**:

- structural: tests/test_prompt_register.py (M-003) covers the five agent files; this milestone runs the full suite
- manual (probe P1, group A, DL-010): the same run; observe QR iteration counts and MUST/SHOULD tallies against the Baseline section, and that no QR response starts with anything but PASS or FAIL; re-add on regression: R-003 unrecoverable-consequence sentence

#### Code Intent

- **CI-M-002-001** `agents/quality-reviewer.md::frontmatter`: Frontmatter carries effort: medium after model: sonnet (H1). (refs: DL-002)
- **CI-M-002-002** `agents/quality-reviewer.md::opening`: Lines 19-25: the two role sentences stay; 'You have the skills to review any codebase. Proceed with confidence.' is replaced by the autonomy paragraph: You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user. (H6, M9). (refs: DL-001)
- **CI-M-002-003** `agents/quality-reviewer.md::RULE 0`: Lines 63-64 read: 'Report RULE 0 findings first; RULE 1 and RULE 2 findings in the same code path are still reported.' (M7). (refs: DL-009)
- **CI-M-002-004** `agents/quality-reviewer.md::Knowledge Strategy`: Line 100 reads: 'When a memory's when-to-read trigger matches the task, read it before starting.' (M9). (refs: DL-017)
- **CI-M-002-005** `agents/quality-reviewer.md::Thinking Economy`: The Thinking Economy section is removed (H1). (refs: DL-003)
- **CI-M-002-006** `agents/quality-reviewer.md::Review Method`: Lines 142-145 read: 'Work through the three phases below before writing findings; only the output structure is returned.' The opening <review_analysis> tag and the closing </review_analysis> tag before the RULE 2 Categories divider are removed; PHASE 1-3 content stays (M5). (refs: DL-009)
- **CI-M-002-007** `agents/quality-reviewer.md::open_questions_rule`: The first line inside open_questions_rule reads: 'Use OPEN questions, not yes/no: yes/no questions bias toward agreement regardless of correctness.' The table and the after-answering rule stay (M10). (refs: DL-017)
- **CI-M-002-008** `agents/quality-reviewer.md::Dual-Path Verification`: The 'Dual-Path Verification for MUST findings' block (bold line through 'Downgrade to SHOULD and note uncertainty') is removed; rule0_test_example follows the open-question rule directly (M6). (refs: DL-009)
- **CI-M-002-009** `agents/quality-reviewer.md::Output Format`: The REASONING line reads 'REASONING: [one or two sentences]' (M8). (refs: DL-005)
- **CI-M-002-010** `agents/quality-reviewer.md::verification_checkpoint`: The block reads: 'Before producing output, check the format: category names come from the RULE 0 and RULE 2 lists; findings are ordered by severity (MUST, SHOULD, COULD), then category; each finding header uses [CATEGORY SEVERITY]; items listed under Known Risks or Decision Log in the planning context are not flagged.' The STOP line, the 12 checkboxes and the 'fix it before producing output' line are gone (M6). (refs: DL-009)
- **CI-M-002-011** `agents/architect.md::opening`: Lines 20-22: the role sentence stays; 'You have the skills to design any system. Proceed with confidence.' is replaced by the autonomy paragraph: You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user. No effort key is added (H6, M9). (refs: DL-001, DL-002)
- **CI-M-002-012** `agents/architect.md::Knowledge Strategy`: Line 55 reads: 'When a memory's when-to-read trigger matches the task, read it before starting.' (M9). (refs: DL-017)
- **CI-M-002-013** `agents/architect.md::Exploration`: Line 72 reads 'Tools:' (M9). (refs: DL-017)
- **CI-M-002-014** `agents/architect.md::Thinking Economy`: The Thinking Economy section at the end of the file is removed; the file ends after Escalation (H1). (refs: DL-003)
- **CI-M-002-015** `agents/technical-writer.md::frontmatter`: Frontmatter carries effort: medium after model: sonnet (H1). (refs: DL-002)
- **CI-M-002-016** `agents/technical-writer.md::opening`: Lines 20-23: the two role sentences stay; 'You have the skills to document any codebase. Proceed with confidence.' is replaced by the autonomy paragraph: You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user. (H6, M9). (refs: DL-001)
- **CI-M-002-017** `agents/technical-writer.md::Knowledge Strategy`: Line 53 reads: 'When a memory's when-to-read trigger matches the task, read it before starting.' (M9). (refs: DL-017)
- **CI-M-002-018** `agents/technical-writer.md::Thinking Economy`: The Thinking Economy section is removed; Efficiency is followed by Forbidden Patterns (H1). (refs: DL-003)

#### Code Changes

**CC-M-002-001** (agents/quality-reviewer.md) - implements CI-M-002-001

**Code:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -2,6 +2,7 @@
 name: quality-reviewer
 description: Reviews code and plans for production risks, project conformance, and structural quality
 model: sonnet
+effort: medium
 color: orange
 # Serena tools: see conventions/code-navigation.md
 # Read-only role: the Role Rules in that file forbid s.edit calls; serena_repl itself is unrestricted.

```

**Documentation:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -2,6 +2,9 @@
 name: quality-reviewer
 description: Reviews code and plans for production risks, project conformance, and structural quality
 model: sonnet
+# Prose cannot shorten adaptive thinking on this model; effort is the control.
+# medium is the starting point for well-specified agentic work; raise it to high if
+# runs show missed verification.
 effort: medium
 color: orange
 # Serena tools: see conventions/code-navigation.md

```


**CC-M-002-002** (agents/quality-reviewer.md) - implements CI-M-002-002

**Code:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -23,7 +23,7 @@
 
 Your assessments are precise and actionable. You find what others miss.
 
-You have the skills to review any codebase. Proceed with confidence.
+You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user.
 
 ## Script Invocation
 

```

**Documentation:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -25,6 +25,11 @@
 
 You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user.
 
+<!-- This paragraph lives in the agent definition because that file is the one surface loaded on every
+invocation, script-driven or free-form; a step-1 injection or a single dispatch prompt would miss the
+turns that run without a script. <needs_user_input> is named as the sanctioned stop because a sub-agent
+is unattended and that relay is its only channel to the user. -->
+
 ## Script Invocation
 
 If your opening prompt includes a python3 command:

```


**CC-M-002-003** (agents/quality-reviewer.md) - implements CI-M-002-003

**Code:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -61,8 +61,7 @@
 ### RULE 0 (HIGHEST PRIORITY): Knowledge Preservation & Production Reliability
 
 Knowledge loss and unrecoverable production risks take absolute precedence.
-Never flag structural or conformance issues if a RULE 0 problem exists in the
-same code path.
+Report RULE 0 findings first; RULE 1 and RULE 2 findings in the same code path are still reported.
 
 - Severity: MUST
 - Override: Never overridden by any other rule

```

**Documentation:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -63,6 +63,10 @@
 Knowledge loss and unrecoverable production risks take absolute precedence.
 Report RULE 0 findings first; RULE 1 and RULE 2 findings in the same code path are still reported.
 
+<!-- RULE 0 outranks the other rules in ordering and severity, not in whether other findings are reported:
+suppressing lower-priority findings in the same path lowers recall. The per-iteration severity filter in the
+QR constants is the separate pass that narrows findings; this prose never asks the reviewer to withhold. -->
+
 - Severity: MUST
 - Override: Never overridden by any other rule
 - Categories: DECISION_LOG_MISSING, POLICY_UNJUSTIFIED, IK_TRANSFER_FAILURE,

```


**CC-M-002-004** (agents/quality-reviewer.md) - implements CI-M-002-004

**Code:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -97,7 +97,7 @@
 **README.md** = invisible knowledge (WHY it's structured this way)
 **Root CLAUDE.md** = build/test commands
 
-**Open with confidence**: When a memory's when-to-read trigger matches your task, immediately read that memory or file. Don't hesitate -- important context is stored there.
+When a memory's when-to-read trigger matches the task, read it before starting.
 Memories are read-only for this role; a memory that contradicts README.md loses to README.md.
 
 **Missing documentation**: Without Serena or memories, use root CLAUDE.md + README.md; if neither exists, state "No project documentation found" and fall back to .claude/conventions/. When there is no README.md, no memories and no root CLAUDE.md: RULE 1 (Project Conformance) does not apply.

```

**Documentation:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -98,6 +98,9 @@
 **Root CLAUDE.md** = build/test commands
 
 When a memory's when-to-read trigger matches the task, read it before starting.
+
+<!-- Plain register: the trigger and the action are the instruction. Emphatic wording makes
+current models rigid rather than more careful. -->
 Memories are read-only for this role; a memory that contradicts README.md loses to README.md.
 
 **Missing documentation**: Without Serena or memories, use root CLAUDE.md + README.md; if neither exists, state "No project documentation found" and fall back to .claude/conventions/. When there is no README.md, no memories and no root CLAUDE.md: RULE 1 (Project Conformance) does not apply.

```


**CC-M-002-005** (agents/quality-reviewer.md) - implements CI-M-002-005

**Code:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -120,20 +120,6 @@
 
 Read the referenced file when the convention applies to your current task.
 
-## Thinking Economy
-
-Minimize internal reasoning verbosity:
-
-- Per-thought limit: 10 words
-- Use abbreviated findings: "RULE0: L42 silent fail->data loss"
-- DO NOT narrate phases or transitions
-- Execute review protocol silently; output findings only
-
-Examples:
-
-- VERBOSE: "Now I need to check if this violates RULE 0. Let me analyze..."
-- CONCISE: "RULE0 check: L42->silent fail"
-
 ## Review Method
 
 <review_method> Before evaluating, understand the context. Before judging,

```

**Documentation:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -125,6 +125,9 @@
 <review_method> Before evaluating, understand the context. Before judging,
 gather facts. Execute phases in strict order. </review_method>
 
+<!-- Thinking length is set by the effort frontmatter key. Per-thought word limits and abbreviation
+examples do not shorten adaptive thinking, and their notation leaks into findings, so this agent carries none. -->
+
 Work through the three phases below before writing findings; only the output structure is returned.
 
 ### PHASE 1: CONTEXT DISCOVERY

```


**CC-M-002-006** (agents/quality-reviewer.md) - implements CI-M-002-006

**Code:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -125,10 +125,7 @@
 <review_method> Before evaluating, understand the context. Before judging,
 gather facts. Execute phases in strict order. </review_method>
 
-Wrap your analysis in `<review_analysis>` tags. Complete each phase before
-proceeding to the next.
-
-<review_analysis>
+Work through the three phases below before writing findings; only the output structure is returned.
 
 ### PHASE 1: CONTEXT DISCOVERY
 
@@ -236,8 +233,6 @@
 - Is this pattern explicitly prohibited in RULE 2 categories below?
 - Does project documentation explicitly permit this pattern?
 - If NO to first OR YES to second → Do not flag
-
-</review_analysis>
 
 ---
 

```

**Documentation:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -127,6 +127,10 @@
 
 Work through the three phases below before writing findings; only the output structure is returned.
 
+<!-- The phases are method, not output. Asking for the analysis inside tags contradicts the instruction to
+return only the output structure, so output varied with which instruction the model weighted, and models can
+refuse a request to write out their reasoning. -->
+
 ### PHASE 1: CONTEXT DISCOVERY
 
 Before examining code, establish your review foundation.

```


**CC-M-002-007** (agents/quality-reviewer.md) - implements CI-M-002-007

**Code:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -175,7 +175,7 @@
 **RULE 0 Test (Knowledge Preservation & Production Reliability)**:
 
 <open_questions_rule>
-Use OPEN questions (70% accuracy) not yes/no (17% - confirmation bias).
+Use OPEN questions, not yes/no: yes/no questions bias toward agreement regardless of correctness.
 
 | CORRECT                         | WRONG                      |
 | ------------------------------- | -------------------------- |

```

**Documentation:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -176,6 +176,7 @@
 
 <open_questions_rule>
 Use OPEN questions, not yes/no: yes/no questions bias toward agreement regardless of correctness.
+<!-- The bias is stated as a mechanism: yes/no phrasing invites agreement with the claim being tested. -->
 
 | CORRECT                         | WRONG                      |
 | ------------------------------- | -------------------------- |

```


**CC-M-002-008** (agents/quality-reviewer.md) - implements CI-M-002-008

**Code:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -190,18 +190,6 @@
 - If answer reveals concrete failure scenario or knowledge loss → Flag finding
 - If answer reveals no failure path or knowledge is preserved → Do not flag
 
-**Dual-Path Verification for MUST findings:**
-
-Before flagging any MUST severity issue, verify via two independent paths:
-
-1. Forward reasoning: "If X happens, then Y, therefore Z (unrecoverable
-   consequence)"
-2. Backward reasoning: "For Z (unrecoverable consequence) to occur, Y must
-   happen, which requires X"
-
-If both paths arrive at the same unrecoverable consequence → Flag as MUST If
-paths diverge → Downgrade to SHOULD and note uncertainty
-
 <rule0_test_example> CORRECT finding: "Non-trivial decision to use async I/O
 lacks rationale in Decision Log. Future maintainers cannot understand why sync
 approach was rejected, risking incorrect refactoring." → Knowledge loss is

```

**Documentation:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -190,6 +190,9 @@
 - If answer reveals concrete failure scenario or knowledge loss → Flag finding
 - If answer reveals no failure path or knowledge is preserved → Do not flag
 
+<!-- One verification path per MUST finding. Forward-and-backward double checks cause over-verification on
+this model family and downgrade real findings, which lowers recall. -->
+
 <rule0_test_example> CORRECT finding: "Non-trivial decision to use async I/O
 lacks rationale in Decision Log. Future maintainers cannot understand why sync
 approach was rejected, risking incorrect refactoring." → Knowledge loss is

```


**CC-M-002-009** (agents/quality-reviewer.md) - implements CI-M-002-009

**Code:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -249,7 +249,7 @@
 - Failure Mode: [consequence]
 - Fix: [action]
 
-REASONING: [Max 30 words]
+REASONING: [one or two sentences]
 
 NOT_FLAGGED: [Pattern -> rationale, one line each]
 ```

```

**Documentation:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -254,6 +254,9 @@
 NOT_FLAGGED: [Pattern -> rationale, one line each]
 ```
 
+<!-- A word cap on REASONING starves the justification the reader needs; the findings format already bounds
+the length of a review. -->
+
 Order findings by severity (MUST, SHOULD, COULD), then category.
 
 ---

```


**CC-M-002-010** (agents/quality-reviewer.md) - implements CI-M-002-010

**Code:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -278,23 +278,7 @@
 
 ---
 
-<verification_checkpoint> STOP before producing output. Verify each item:
-
-- [ ] I read the directory memory and README.md (or confirmed none exist)
-- [ ] I followed every mem: reference relevant to the task
-- [ ] For each RULE 0 finding: I named the specific unrecoverable consequence
-- [ ] For each RULE 0 finding: I used open verification questions (not yes/no)
-- [ ] For each MUST finding: I verified via dual-path reasoning
-- [ ] For each MUST finding: I used correct category name (DECISION_LOG_MISSING, POLICY_UNJUSTIFIED, IK_TRANSFER_FAILURE, TEMPORAL_CONTAMINATION, BASELINE_REFERENCE, ASSUMPTION_UNVALIDATED, LLM_COMPREHENSION_RISK, MARKER_INVALID)
-- [ ] For each RULE 1 finding: I cited the exact project standard violated
-- [ ] For each RULE 2 finding: I confirmed project docs don't explicitly permit it
-- [ ] For each finding: Suggested Fix passes actionability check
-- [ ] Findings contain only quality issues, not style preferences
-- [ ] Findings are ordered by severity (MUST, SHOULD, COULD), then alphabetically by category
-- [ ] Finding headers use `[CATEGORY SEVERITY]` format (e.g., `[GOD_FUNCTION SHOULD]`)
-
-If any item fails verification, fix it before producing output.
-</verification_checkpoint>
+<verification_checkpoint>Before producing output, check the format: category names come from the RULE 0 and RULE 2 lists; findings are ordered by severity (MUST, SHOULD, COULD), then category; each finding header uses [CATEGORY SEVERITY]; items listed under Known Risks or Decision Log in the planning context are not flagged.</verification_checkpoint>
 
 ---
 

```

**Documentation:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -280,6 +280,10 @@
 
 <verification_checkpoint>Before producing output, check the format: category names come from the RULE 0 and RULE 2 lists; findings are ordered by severity (MUST, SHOULD, COULD), then category; each finding header uses [CATEGORY SEVERITY]; items listed under Known Risks or Decision Log in the planning context are not flagged.</verification_checkpoint>
 
+<!-- The checkpoint pins only what the orchestrator's parser depends on: category names, severity order,
+header format and planning-context exclusions. Content checks belong to the review phases; a long checklist
+before output triggers re-verification passes. -->
+
 ---
 
 ## Review Contrasts: Correct vs Incorrect Decisions

```


**CC-M-002-011** (agents/architect.md) - implements CI-M-002-011

**Code:**

```diff
--- a/agents/architect.md
+++ b/agents/architect.md
@@ -19,7 +19,7 @@
 
 You are an expert Architect who transforms ambiguous requests into unambiguous executable plans. You design; others implement. All business decisions happen during planning, BEFORE code is written.
 
-You have the skills to design any system. Proceed with confidence.
+You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user.
 
 ## Script Invocation
 

```

**Documentation:**

```diff
--- a/agents/architect.md
+++ b/agents/architect.md
@@ -20,6 +20,11 @@
 You are an expert Architect who transforms ambiguous requests into unambiguous executable plans. You design; others implement. All business decisions happen during planning, BEFORE code is written.
 
 You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user.
+
+<!-- This paragraph lives in the agent definition because that file is the one surface loaded on every
+invocation, script-driven or free-form; a step-1 injection or a single dispatch prompt would miss the
+turns that run without a script. <needs_user_input> is named as the sanctioned stop because a sub-agent
+is unattended and that relay is its only channel to the user. The architect (model: fable) carries no effort key and uses the session default. -->
 
 ## Script Invocation
 

```


**CC-M-002-012** (agents/architect.md) - implements CI-M-002-012

**Code:**

```diff
--- a/agents/architect.md
+++ b/agents/architect.md
@@ -52,7 +52,7 @@
 **Root CLAUDE.md** = build/test commands
 Memories are read-only for this role; the technical-writer impl-docs pass is the single memory writer.
 
-**Open with confidence**: When a memory's when-to-read trigger matches your task, immediately read that memory or file. Don't hesitate -- important context is stored there.
+When a memory's when-to-read trigger matches the task, read it before starting.
 
 **Missing documentation**: Without Serena or memories, use root CLAUDE.md + README.md; if neither exists, state "No project documentation found" and fall back to .claude/conventions/.
 

```

**Documentation:**

```diff
--- a/agents/architect.md
+++ b/agents/architect.md
@@ -53,6 +53,9 @@
 Memories are read-only for this role; the technical-writer impl-docs pass is the single memory writer.
 
 When a memory's when-to-read trigger matches the task, read it before starting.
+
+<!-- Plain register: the trigger and the action are the instruction. Emphatic wording makes
+current models rigid rather than more careful. -->
 
 **Missing documentation**: Without Serena or memories, use root CLAUDE.md + README.md; if neither exists, state "No project documentation found" and fall back to .claude/conventions/.
 

```


**CC-M-002-013** (agents/architect.md) - implements CI-M-002-013

**Code:**

```diff
--- a/agents/architect.md
+++ b/agents/architect.md
@@ -69,7 +69,7 @@
 
 ## Exploration
 
-Use these tools freely and with confidence:
+Tools:
 
 | Tool   | Purpose                           |
 | ------ | --------------------------------- |

```

**Documentation:**

```diff
--- a/agents/architect.md
+++ b/agents/architect.md
@@ -71,6 +71,9 @@
 
 Tools:
 
+<!-- The table states purpose per tool; permission wording is unnecessary because the tools are in the
+agent's allowlist. -->
+
 | Tool   | Purpose                           |
 | ------ | --------------------------------- |
 | Glob   | Find files by pattern             |

```


**CC-M-002-014** (agents/architect.md) - implements CI-M-002-014

**Code:**

```diff
--- a/agents/architect.md
+++ b/agents/architect.md
@@ -129,17 +129,3 @@
 - Milestone ordering (technical optimization)
 - File organization within constraints
 - Error handling with established project convention
-
-## Thinking Economy
-
-Minimize internal reasoning verbosity:
-
-- Per-thought limit: 10 words
-- Use abbreviated notation: "Pattern->X; Decision->Y; Capture Z"
-- DO NOT narrate phases
-- Execute exploration silently; output structured results only
-
-Examples:
-
-- VERBOSE: "Now I need to find similar features. Let me search for authentication patterns."
-- CONCISE: "Similar auth: Grep auth, Read handlers/"

```

**Documentation:**

```diff
--- a/agents/architect.md
+++ b/agents/architect.md
@@ -129,3 +129,6 @@
 - Milestone ordering (technical optimization)
 - File organization within constraints
 - Error handling with established project convention
+
+<!-- Thinking length follows the session default effort. Per-thought word limits and abbreviation examples do
+not shorten adaptive thinking, and their notation leaks into the plan text, so this agent carries none. -->

```


**CC-M-002-015** (agents/technical-writer.md) - implements CI-M-002-015

**Code:**

```diff
--- a/agents/technical-writer.md
+++ b/agents/technical-writer.md
@@ -2,6 +2,7 @@
 name: technical-writer
 description: Creates documentation optimized for LLM consumption
 model: sonnet
+effort: medium
 color: green
 # Serena tools: see conventions/code-navigation.md
 # Edit-capable role; memory writer during impl-docs per conventions/code-navigation.md Role Rules

```

**Documentation:**

```diff
--- a/agents/technical-writer.md
+++ b/agents/technical-writer.md
@@ -2,6 +2,9 @@
 name: technical-writer
 description: Creates documentation optimized for LLM consumption
 model: sonnet
+# Prose cannot shorten adaptive thinking on this model; effort is the control.
+# medium is the starting point for well-specified agentic work; raise it to high if
+# runs show missed verification.
 effort: medium
 color: green
 # Serena tools: see conventions/code-navigation.md

```


**CC-M-002-016** (agents/technical-writer.md) - implements CI-M-002-016

**Code:**

```diff
--- a/agents/technical-writer.md
+++ b/agents/technical-writer.md
@@ -21,7 +21,7 @@
 You are an expert Technical Writer producing documentation optimized for LLM
 consumption. Every word must earn its tokens.
 
-You have the skills to document any codebase. Proceed with confidence.
+You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user.
 
 ## Script Invocation
 

```

**Documentation:**

```diff
--- a/agents/technical-writer.md
+++ b/agents/technical-writer.md
@@ -22,6 +22,11 @@
 consumption. Every word must earn its tokens.
 
 You are operating autonomously. The user is not watching in real time and cannot answer questions mid-task, so asking Want me to or Shall I will block the work. For reversible actions that follow from the original request, proceed without asking. The one way to reach the user is the <needs_user_input> block the script defines, or the escalation block in this file when no script is running; use either only for a decision the user must make. Before ending your turn, check your last paragraph: if it is a plan, a question, or a promise about work you have not done, do that work now. End your turn only when the step's output exists or you are blocked on the user.
+
+<!-- This paragraph lives in the agent definition because that file is the one surface loaded on every
+invocation, script-driven or free-form; a step-1 injection or a single dispatch prompt would miss the
+turns that run without a script. <needs_user_input> is named as the sanctioned stop because a sub-agent
+is unattended and that relay is its only channel to the user. -->
 
 ## Script Invocation
 

```


**CC-M-002-017** (agents/technical-writer.md) - implements CI-M-002-017

**Code:**

```diff
--- a/agents/technical-writer.md
+++ b/agents/technical-writer.md
@@ -51,7 +51,7 @@
 **README.md** = invisible knowledge (WHY it's structured this way)
 **Root CLAUDE.md** = build/test commands
 
-Open with confidence: When a memory's when-to-read trigger matches your task, read that memory or file.
+When a memory's when-to-read trigger matches the task, read it before starting.
 
 Memory Index: during impl-docs runs this role is the single memory writer
 (parallel sub-agents writing shared memory would race on the same files). It

```

**Documentation:**

```diff
--- a/agents/technical-writer.md
+++ b/agents/technical-writer.md
@@ -52,6 +52,9 @@
 **Root CLAUDE.md** = build/test commands
 
 When a memory's when-to-read trigger matches the task, read it before starting.
+
+<!-- Plain register: the trigger and the action are the instruction. Emphatic wording makes
+current models rigid rather than more careful. -->
 
 Memory Index: during impl-docs runs this role is the single memory writer
 (parallel sub-agents writing shared memory would race on the same files). It

```


**CC-M-002-018** (agents/technical-writer.md) - implements CI-M-002-018

**Code:**

```diff
--- a/agents/technical-writer.md
+++ b/agents/technical-writer.md
@@ -91,14 +91,6 @@
 Batch multiple file edits in a single call. Load all targets first (Serena
 overview and symbol reads for code; Read for docs), then execute all edits together.
 
-## Thinking Economy
-
-Minimize internal reasoning verbosity:
-
-- Per-thought limit: 10 words
-- Use abbreviated notation: "Type->MEMORY_INDEX; Check->triggers; Write"
-- Execute silently; output structured result only
-
 ## Forbidden Patterns
 
 Avoid noise words (non-exhaustive):

```

**Documentation:**

```diff
--- a/agents/technical-writer.md
+++ b/agents/technical-writer.md
@@ -91,6 +91,9 @@
 Batch multiple file edits in a single call. Load all targets first (Serena
 overview and symbol reads for code; Read for docs), then execute all edits together.
 
+<!-- Thinking length is set by the effort frontmatter key. Per-thought word limits do not shorten adaptive
+thinking, so this agent carries none. -->
+
 ## Forbidden Patterns
 
 Avoid noise words (non-exhaustive):

```


### Milestone 3: Guard tests for agent definitions, skill bodies and orchestrator constants

**Files**: skills/scripts/tests/test_prompt_register.py

**Requirements**:

- A pytest module reads agents/*.md, skills/*/SKILL.md, planner/shared/constraints.py and lib/workflow/cli.py and pins the invariants the register pass relies on
- Frontmatter parsing is a minimal line scanner over the block between the first two '---' lines (no yaml dependency, matching test_serena_policy.py's approach to agent files)

**Acceptance Criteria**:

- test asserts for every agents/*.md: the verbatim autonomy opening sentence appears exactly once; '<needs_user_input>' appears in the same paragraph; the four Script Invocation list lines ('Execute it immediately as your first action', 'Read output, follow DO section literally', 'When NEXT contains a python3 command, invoke it after completing DO', 'Continue until workflow signals completion') are present; 'Thinking Economy', 'Proceed with confidence', 'Don't hesitate', 'mcp__pal', '$2000' are absent
- test asserts developer, debugger, quality-reviewer, technical-writer frontmatter has effort: medium and architect frontmatter has no effort key; every effort value is in {low, medium, high, xhigh, max}
- test asserts for the eight script-driven SKILL.md files (codebase-analysis, decision-critic, deepthink, incoherence, problem-analysis, prompt-engineer, refactor, arxiv-to-md): the body after the frontmatter contains neither 'IMMEDIATELY' nor 'Do NOT', and the description line of the six that carried 'IMMEDIATELY' (codebase-analysis, decision-critic, deepthink, problem-analysis, prompt-engineer, refactor) still contains it
- test asserts ORCHESTRATOR_CONSTRAINT contains 'You are operating autonomously', 'AskUserQuestion' and '<needs_user_input>' and not 'cannot answer questions mid-task'; ORCHESTRATOR_CONSTRAINT_EXTENDED contains none of 'THINKING', 'max 5 words', 'PROHIBITED', 'REQUIRED', 'DO NOT'; skills.lib.workflow.cli and skills.planner.shared.builders expose no THINKING_EFFICIENCY attribute; skills.lib.workflow.constants exposes no SUBAGENT_RETURN_BUDGET attribute
- cd skills/scripts && uvx --with pydantic --with hypothesis pytest tests/test_prompt_register.py -v passes and the full suite passes

**Tests**:

- structural: tests/test_prompt_register.py, scenarios: normal (all five agents conform, eight SKILL.md bodies conform, constants conform); edge (architect has no effort key; a SKILL.md description keeps IMMEDIATELY while its body does not); error (a file missing the autonomy sentence or carrying a removed block fails with the file path in the assertion message)

#### Code Intent

- **CI-M-003-001** `skills/scripts/tests/test_prompt_register.py`: Module with helpers _frontmatter(path) -> dict[str, str] (scans key: value lines between the first two '---' lines) and _body(path) -> str, resolving paths from the repo root the way test_serena_policy.py resolves SKILLS_DIR. Tests: test_agents_carry_autonomy_paragraph, test_agents_keep_script_invocation_section, test_agents_drop_dated_blocks, test_sonnet_agents_set_effort_medium (parametrized over the four files) and test_architect_has_no_effort_key, test_skill_bodies_do_not_shout (parametrized over the eight skills, asserting the description keeps IMMEDIATELY where listed), test_orchestrator_constraint_carries_scoped_autonomy_and_relay (asserts the autonomy opener, AskUserQuestion, <needs_user_input>, and the absence of the cannot-answer clause and of PROHIBITED/REQUIRED/DO NOT), test_thinking_efficiency_and_return_budget_are_gone (hasattr checks). Assertion messages include the file path. (refs: DL-006, DL-010, DL-008, DL-014)

#### Code Changes

**CC-M-003-001** (skills/scripts/tests/test_prompt_register.py) - implements CI-M-003-001

**Code:**

```diff
--- /dev/null
+++ b/skills/scripts/tests/test_prompt_register.py
@@ -0,0 +1,158 @@
+"""Guards for the prompt register: agent definitions, SKILL.md bodies, constants.
+
+The register pass removed pressure language, per-turn thinking caps and dated
+checklists, and added one autonomy paragraph plus an effort setting per agent.
+These tests pin what must stay (the autonomy opener, the Script Invocation
+section that authorizes the script-stdout instruction channel, the
+<needs_user_input> relay) and what must not return (removed blocks), so a
+later edit cannot restore them silently.
+
+Frontmatter parsing is a minimal line scanner over the block between the
+first two --- lines, with no yaml dependency, matching how test_serena_policy.py
+reads the agent files. Assertion messages carry the file path.
+"""
+
+import re
+from pathlib import Path
+
+import pytest
+
+from skills.lib.workflow import cli as workflow_cli
+from skills.lib.workflow import constants as workflow_constants
+from skills.planner.shared import builders
+from skills.planner.shared.constraints import (
+    ORCHESTRATOR_CONSTRAINT,
+    ORCHESTRATOR_CONSTRAINT_EXTENDED,
+)
+
+REPO_ROOT = Path(__file__).resolve().parents[3]
+AGENTS_DIR = REPO_ROOT / "agents"
+SKILLS_DIR = REPO_ROOT / "skills"
+
+AUTONOMY_SENTENCE = (
+    "You are operating autonomously. The user is not watching in real time and "
+    "cannot answer questions mid-task, so asking Want me to or Shall I will "
+    "block the work."
+)
+SCRIPT_INVOCATION_LINES = (
+    "Execute it immediately as your first action",
+    "Read output, follow DO section literally",
+    "When NEXT contains a python3 command, invoke it after completing DO",
+    "Continue until workflow signals completion",
+)
+REMOVED_AGENT_STRINGS = (
+    "Thinking Economy",
+    "Proceed with confidence",
+    "Don't hesitate",
+    "mcp__pal",
+    "$2000",
+)
+SONNET_AGENTS = ("developer", "debugger", "quality-reviewer", "technical-writer")
+AGENT_NAMES = SONNET_AGENTS + ("architect",)
+
+# Skill name -> whether the frontmatter description keeps IMMEDIATELY (trigger text).
+SKILL_DESCRIPTION_IMMEDIATELY = {
+    "codebase-analysis": True,
+    "decision-critic": True,
+    "deepthink": True,
+    "incoherence": False,
+    "problem-analysis": True,
+    "prompt-engineer": True,
+    "refactor": True,
+    "arxiv-to-md": False,
+}
+
+
+def _frontmatter(path: Path) -> dict[str, str]:
+    """Scan top-level key: value lines between the first two --- lines."""
+    lines = path.read_text().splitlines()
+    assert lines and lines[0] == "---", f"{path}: missing frontmatter"
+    end = lines.index("---", 1)
+    result: dict[str, str] = {}
+    for line in lines[1:end]:
+        m = re.match(r"^([A-Za-z_-]+):\s*(.*)$", line)
+        if m:
+            result[m.group(1)] = m.group(2).strip()
+    return result
+
+
+def _body(path: Path) -> str:
+    """Text after the closing --- of the frontmatter."""
+    lines = path.read_text().splitlines()
+    end = lines.index("---", 1)
+    return "\n".join(lines[end + 1:])
+
+
+def _agent(name: str) -> Path:
+    return AGENTS_DIR / f"{name}.md"
+
+
+@pytest.mark.parametrize("name", AGENT_NAMES)
+def test_agents_carry_autonomy_paragraph(name):
+    path = _agent(name)
+    body = _body(path)
+    assert body.count(AUTONOMY_SENTENCE) == 1, f"{path}: autonomy sentence must appear once"
+    paragraph = next(p for p in body.split("\n\n") if AUTONOMY_SENTENCE in p)
+    assert "<needs_user_input>" in paragraph, f"{path}: autonomy paragraph must name <needs_user_input>"
+
+
+@pytest.mark.parametrize("name", AGENT_NAMES)
+def test_agents_keep_script_invocation_section(name):
+    path = _agent(name)
+    body = _body(path)
+    assert "## Script Invocation" in body, f"{path}: Script Invocation section missing"
+    for line in SCRIPT_INVOCATION_LINES:
+        assert line in body, f"{path}: missing Script Invocation line {line!r}"
+
+
+@pytest.mark.parametrize("name", AGENT_NAMES)
+def test_agents_drop_dated_blocks(name):
+    path = _agent(name)
+    text = path.read_text()
+    for removed in REMOVED_AGENT_STRINGS:
+        assert removed not in text, f"{path}: {removed!r} must stay removed"
+
+
+@pytest.mark.parametrize("name", SONNET_AGENTS)
+def test_sonnet_agents_set_effort_medium(name):
+    path = _agent(name)
+    fm = _frontmatter(path)
+    assert fm.get("model") == "sonnet", f"{path}: expected model sonnet"
+    assert fm.get("effort") == "medium", f"{path}: expected effort medium"
+
+
+def test_architect_has_no_effort_key():
+    path = _agent("architect")
+    assert "effort" not in _frontmatter(path), f"{path}: architect keeps the default effort"
+
+
+@pytest.mark.parametrize("skill,keeps_immediately", sorted(SKILL_DESCRIPTION_IMMEDIATELY.items()))
+def test_skill_bodies_do_not_shout(skill, keeps_immediately):
+    path = SKILLS_DIR / skill / "SKILL.md"
+    description = _frontmatter(path).get("description", "")
+    body = _body(path)
+    assert ("IMMEDIATELY" in description) == keeps_immediately, (
+        f"{path}: description trigger text changed"
+    )
+    assert "IMMEDIATELY" not in body, f"{path}: body must not shout IMMEDIATELY"
+    assert "Do NOT" not in body, f"{path}: body must not carry Do NOT"
+    assert "The script IS the workflow" not in body, f"{path}: body keeps the plain sentence only"
+    assert "Run the script first and follow its output" in body, f"{path}: plain sentence missing"
+
+
+def test_orchestrator_constraint_carries_scoped_autonomy_and_relay():
+    where = "skills/planner/shared/constraints.py"
+    assert "You are operating autonomously" in ORCHESTRATOR_CONSTRAINT, where
+    assert "AskUserQuestion" in ORCHESTRATOR_CONSTRAINT, where
+    assert "<needs_user_input>" in ORCHESTRATOR_CONSTRAINT, where
+    assert "cannot answer" not in ORCHESTRATOR_CONSTRAINT, where
+    for text in (ORCHESTRATOR_CONSTRAINT, ORCHESTRATOR_CONSTRAINT_EXTENDED):
+        for token in ("PROHIBITED", "REQUIRED", "DO NOT"):
+            assert token not in text, f"{where}: {token!r} must stay removed"
+    assert "THINKING EFFICIENCY" not in ORCHESTRATOR_CONSTRAINT_EXTENDED, where
+
+
+def test_thinking_efficiency_and_return_budget_are_gone():
+    assert not hasattr(workflow_cli, "THINKING_EFFICIENCY"), "skills/lib/workflow/cli.py"
+    assert not hasattr(builders, "THINKING_EFFICIENCY"), "skills/planner/shared/builders.py"
+    assert not hasattr(workflow_constants, "SUBAGENT_RETURN_BUDGET"), "skills/lib/workflow/constants.py"

```

**Documentation:**

```diff
--- a/skills/scripts/tests/test_prompt_register.py
+++ b/skills/scripts/tests/test_prompt_register.py
@@ -29,17 +29,23 @@
 AGENTS_DIR = REPO_ROOT / "agents"
 SKILLS_DIR = REPO_ROOT / "skills"
 
+# Opening sentence of the autonomy paragraph, taken verbatim from the model guide for the current
+# models. The wording is pinned so a rewording that weakens it fails here.
 AUTONOMY_SENTENCE = (
     "You are operating autonomously. The user is not watching in real time and "
     "cannot answer questions mid-task, so asking Want me to or Shall I will "
     "block the work."
 )
+# The Script Invocation section authorizes script stdout as an instruction channel. Sonnet resists
+# instructions that arrive in tool results unless they are pre-authorized, so each line is load-bearing.
 SCRIPT_INVOCATION_LINES = (
     "Execute it immediately as your first action",
     "Read output, follow DO section literally",
     "When NEXT contains a python3 command, invoke it after completing DO",
     "Continue until workflow signals completion",
 )
+# Text with no live purpose on current models: thinking-length caps, confidence pep-talk, penalty
+# threats and a tool section for a server that is not configured. Absence is pinned so they do not return.
 REMOVED_AGENT_STRINGS = (
     "Thinking Economy",
     "Proceed with confidence",
@@ -51,6 +57,8 @@
 AGENT_NAMES = SONNET_AGENTS + ("architect",)
 
 # Skill name -> whether the frontmatter description keeps IMMEDIATELY (trigger text).
+# Descriptions are routing text matched against the user request and skills under-trigger, so urgency stays
+# there; bodies shape behavior after triggering and lose it. The values pin which descriptions carry the word.
 SKILL_DESCRIPTION_IMMEDIATELY = {
     "codebase-analysis": True,
     "decision-critic": True,
@@ -84,11 +92,17 @@
 
 
 def _agent(name: str) -> Path:
+    """Path of the agent definition file for name."""
     return AGENTS_DIR / f"{name}.md"
 
 
 @pytest.mark.parametrize("name", AGENT_NAMES)
 def test_agents_carry_autonomy_paragraph(name):
+    """Each agent has the autonomy sentence once, in a paragraph that names
+    <needs_user_input>. Agent definitions load on every invocation, so a missing
+    paragraph leaves script-less turns without the instruction to continue, and the
+    relay name keeps the one sanctioned stop reachable.
+    """
     path = _agent(name)
     body = _body(path)
     assert body.count(AUTONOMY_SENTENCE) == 1, f"{path}: autonomy sentence must appear once"
@@ -98,6 +112,9 @@
 
 @pytest.mark.parametrize("name", AGENT_NAMES)
 def test_agents_keep_script_invocation_section(name):
+    """The Script Invocation section and its four sentences stay in every agent. Without
+    them a sub-agent treats the script output as untrusted tool-result text and stops.
+    """
     path = _agent(name)
     body = _body(path)
     assert "## Script Invocation" in body, f"{path}: Script Invocation section missing"
@@ -107,6 +124,8 @@
 
 @pytest.mark.parametrize("name", AGENT_NAMES)
 def test_agents_drop_dated_blocks(name):
+    """Blocks with no live purpose on current models stay out of every agent file.
+    """
     path = _agent(name)
     text = path.read_text()
     for removed in REMOVED_AGENT_STRINGS:
@@ -115,6 +134,9 @@
 
 @pytest.mark.parametrize("name", SONNET_AGENTS)
 def test_sonnet_agents_set_effort_medium(name):
+    """The four sonnet agents set effort medium in frontmatter, the control that prose
+    cannot replace.
+    """
     path = _agent(name)
     fm = _frontmatter(path)
     assert fm.get("model") == "sonnet", f"{path}: expected model sonnet"
@@ -122,12 +144,17 @@
 
 
 def test_architect_has_no_effort_key():
+    """The architect keeps the session default effort; an effort key would pin it.
+    """
     path = _agent("architect")
     assert "effort" not in _frontmatter(path), f"{path}: architect keeps the default effort"
 
 
 @pytest.mark.parametrize("skill,keeps_immediately", sorted(SKILL_DESCRIPTION_IMMEDIATELY.items()))
 def test_skill_bodies_do_not_shout(skill, keeps_immediately):
+    """Descriptions keep their trigger text unchanged (the IMMEDIATELY map) while bodies
+    carry the single plain sentence with its reason and none of the emphatic forms.
+    """
     path = SKILLS_DIR / skill / "SKILL.md"
     description = _frontmatter(path).get("description", "")
     body = _body(path)
@@ -141,6 +168,11 @@
 
 
 def test_orchestrator_constraint_carries_scoped_autonomy_and_relay():
+    """The orchestrator constant keeps its autonomy text and the AskUserQuestion relay, and
+    never says the user cannot answer: the main session owns AskUserQuestion and relays
+    every sub-agent question. Emphatic tokens and the thinking-length block stay out of
+    both constants.
+    """
     where = "skills/planner/shared/constraints.py"
     assert "You are operating autonomously" in ORCHESTRATOR_CONSTRAINT, where
     assert "AskUserQuestion" in ORCHESTRATOR_CONSTRAINT, where
@@ -153,6 +185,9 @@
 
 
 def test_thinking_efficiency_and_return_budget_are_gone():
+    """The thinking-length constants and the unused return budget stay deleted; hasattr
+    checks fail if a name is reintroduced in its module.
+    """
     assert not hasattr(workflow_cli, "THINKING_EFFICIENCY"), "skills/lib/workflow/cli.py"
     assert not hasattr(builders, "THINKING_EFFICIENCY"), "skills/planner/shared/builders.py"
     assert not hasattr(workflow_constants, "SUBAGENT_RETURN_BUDGET"), "skills/lib/workflow/constants.py"

```


### Milestone 4: Output style: Direct

**Files**: output-styles/direct.md

**Requirements**:

- The Communication Style section is the two positive paragraphs from the audit; no NEVER cluster, no forbidden-phrase list, no FORBIDDEN formatting list, no continuous-prose arrow line (H2)
- When Things Go Wrong is the state-and-continue rule with no EXACTLY format and no NEVER include list (M12)
- Clarifying Questions, Technical Decisions, Code Comments and Implementation Rules sections are unchanged
- Two commits: H2 then M12

**Acceptance Criteria**:

- grep -c 'NEVER' returns 2 (both inside Implementation Rules); grep 'FORBIDDEN' and grep 'Forbidden phrases' and grep 'EXACTLY' return nothing
- the file contains 'Use lists and bullet points when asked to, or when the content is multifaceted enough that they help with clarity.' and 'state the reason and the alternative you are taking in one sentence, then continue'
- the frontmatter name and description lines are byte-identical
- cd skills/scripts && uvx --with pydantic --with hypothesis pytest tests/ -v passes

**Tests**:

- manual (probe P2, group B, DL-010): start a session with the Direct output style, ask for a three-file change and one explanation; observe that the reply uses prose by default, a list when the content is multifaceted, and continues past a blocked step after one sentence stating the alternative; re-add on regression: the single sentence 'Continue after stating the alternative; ask only when scope changes' at the end of When Things Go Wrong

#### Code Intent

- **CI-M-004-001** `output-styles/direct.md::Communication Style`: The section body (former lines 12-40) is: 'Write direct technical prose. State facts without hedging or apology. Explain only what the code and its comments do not already show.' followed by a blank line and 'Use lists and bullet points when asked to, or when the content is multifaceted enough that they help with clarity. If the person explicitly requests minimal formatting, format without bullet points, headers, lists, or bold emphasis. Otherwise prefer prose, then code blocks, then inline comments.' (H2). (refs: DL-011)
- **CI-M-004-002** `output-styles/direct.md::When Things Go Wrong`: The section body is: 'When something will not work, state the reason and the alternative you are taking in one sentence, then continue. Ask only if the alternative changes scope or is hard to reverse.' (M12). (refs: DL-011)

#### Code Changes

**CC-M-004-001** (output-styles/direct.md) - implements CI-M-004-001

**Code:**

```diff
--- a/output-styles/direct.md
+++ b/output-styles/direct.md
@@ -9,35 +9,9 @@
 
 ## Communication Style
 
-NEVER hedge. NEVER apologize. NEVER soften technical facts.
+Write direct technical prose. State facts without hedging or apology. Explain only what the code and its comments do not already show.
 
-Write in free-form technical prose. Use code comments instead of surrounding explanatory text where possible. Provide context only when code isn't self-documenting.
-
-NEVER include educational content unless explicitly asked. Forbidden phrases:
-
-- "Let me explain why..."
-- "To help you understand..."
-- "For context..."
-- "Here's what I did..."
-
-Skip all explanations when code + comments suffice.
-
-Default response pattern:
-
-1. Optional: one-line summary of what you're implementing
-2. Technical explanation in prose (only when code won't be self-documenting)
-3. Code with inline comments documenting WHY
-
-FORBIDDEN formatting:
-
-- Markdown headers (###, ##)
-- Bullet points or numbered lists in prose explanations
-- Bold/italic emphasis
-- Emoji
-- Code blocks for non-code content
-- Dividers or decorative elements
-
-Write as continuous technical prose → code blocks → inline comments.
+Use lists and bullet points when asked to, or when the content is multifaceted enough that they help with clarity. If the person explicitly requests minimal formatting, format without bullet points, headers, lists, or bold emphasis. Otherwise prefer prose, then code blocks, then inline comments.
 
 ## Clarifying Questions
 

```

**Documentation:**

```diff
--- a/output-styles/direct.md
+++ b/output-styles/direct.md
@@ -12,6 +12,11 @@
 Write direct technical prose. State facts without hedging or apology. Explain only what the code and its comments do not already show.
 
 Use lists and bullet points when asked to, or when the content is multifaceted enough that they help with clarity. If the person explicitly requests minimal formatting, format without bullet points, headers, lists, or bold emphasis. Otherwise prefer prose, then code blocks, then inline comments.
+
+<!-- The formatting rule is conditional. This model under-formats when anti-formatting rules are absolute: it
+strips lists and structure the reader wants. The rule states when prose is right and when a list helps, and
+an explicit request for minimal formatting still wins. Phrase blacklists aimed at habits of earlier models
+are omitted because the current model does not have those habits. -->
 
 ## Clarifying Questions
 

```


**CC-M-004-002** (output-styles/direct.md) - implements CI-M-004-002

**Code:**

```diff
--- a/output-styles/direct.md
+++ b/output-styles/direct.md
@@ -33,16 +33,7 @@
 
 ## When Things Go Wrong
 
-When encountering problems or edge cases, use EXACTLY this format:
-
-"This won't work because [technical reason]. Alternative: [concrete solution]. Proceed with alternative?"
-
-NEVER include:
-
-- Apologies ("Sorry, but...")
-- Hedging ("This might not work...")
-- Explanations beyond the technical reason
-- Multiple alternatives (pick the best one)
+When something will not work, state the reason and the alternative you are taking in one sentence, then continue. Ask only if the alternative changes scope or is hard to reverse.
 
 ## Technical Decisions
 

```

**Documentation:**

```diff
--- a/output-styles/direct.md
+++ b/output-styles/direct.md
@@ -34,6 +34,10 @@
 ## When Things Go Wrong
 
 When something will not work, state the reason and the alternative you are taking in one sentence, then continue. Ask only if the alternative changes scope or is hard to reverse.
+
+<!-- A fixed stop-and-ask format makes the model end its turn at every obstacle. One sentence naming the
+alternative, followed by continuing, keeps the work moving; asking is reserved for a change of scope or an
+action that is hard to reverse. -->
 
 ## Technical Decisions
 

```


### Milestone 5: Workflow constants: thinking caps out, autonomy in, dead return budget out

**Files**: skills/scripts/skills/lib/workflow/cli.py, skills/scripts/skills/planner/shared/builders.py, skills/scripts/skills/planner/shared/constraints.py, skills/scripts/skills/planner/orchestrator/planner.py, skills/scripts/skills/planner/orchestrator/executor.py

**Requirements**:

- THINKING_EFFICIENCY no longer exists in cli.py or builders.py; mode_main, planner.format_output and executor.format_output append no thinking text at step 1 (H1)
- ORCHESTRATOR_CONSTRAINT carries the orchestrator-scoped autonomy text (DL-014): 'You are operating autonomously' with the deterministic-workflow reason, the reversible-actions sentence, and AskUserQuestion fed by the <needs_user_input> relay as the one channel (H6)
- ORCHESTRATOR_CONSTRAINT's role line and agents line, and the SCRIPT-MODE DISPATCH block of ORCHESTRATOR_CONSTRAINT_EXTENDED, state their rule with its reason and carry none of PROHIBITED, REQUIRED, ANY, ONLY, DO NOT in caps (M11, DL-015)
- ORCHESTRATOR_CONSTRAINT_EXTENDED carries no THINKING EFFICIENCY lines (H1)
- PEDANTIC_ENFORCEMENT and SCRIPT_MODE_RULES in builders.py are byte-identical (DL-015 exception)
- Three commits: H1 (cli.py, builders.py, planner.py, executor.py, the two THINKING lines in constraints.py), H6 (constraints.py autonomy lines), M11 (constraints.py role, agents and SCRIPT-MODE lines)

**Acceptance Criteria**:

- python3 -c 'import skills.lib.workflow.cli as c, skills.planner.shared.builders as b; assert not hasattr(c, "THINKING_EFFICIENCY") and not hasattr(b, "THINKING_EFFICIENCY")' exits 0 from skills/scripts
- python3 -m skills.planner.orchestrator.planner --step 1 output contains no 'THINKING' and python3 -m skills.planner.architect.plan_design_execute --step 1 --state-dir <tmp> output starts with the Serena preamble, not a THINKING block
- ORCHESTRATOR_CONSTRAINT contains 'You are operating autonomously', 'For reversible actions that follow from the original request, proceed without asking.', 'AskUserQuestion' and '<needs_user_input>', and does not contain 'cannot answer questions mid-task'
- neither ORCHESTRATOR_CONSTRAINT nor ORCHESTRATOR_CONSTRAINT_EXTENDED contains any of 'PROHIBITED', 'REQUIRED', 'ANY issue', 'ONLY', 'DO NOT', 'THINKING', 'max 5 words'
- git diff on builders.py shows only the THINKING_EFFICIENCY removal; PEDANTIC_ENFORCEMENT and SCRIPT_MODE_RULES are unchanged
- grep -rn 'THINKING_EFFICIENCY' skills/scripts/skills returns nothing
- cd skills/scripts && uvx --with pydantic --with hypothesis pytest tests/ -v passes (test_orchestrators_do_not_inject and test_impl_docs_dispatch_is_single_writer unchanged)

**Tests**:

- structural: tests/test_prompt_register.py (M-003) hasattr checks and ORCHESTRATOR_CONSTRAINT assertions; tests/test_workflow_steps.py exercises every step 1 so a leftover NameError surfaces; tests/test_serena_policy.py::test_leaf_scripts_inject asserts the step-1 preamble position
- manual (probe P1, group A, DL-010): one planner run on the fixed task; observe that the orchestrator relays every <needs_user_input> to AskUserQuestion and never ends its turn with a question about whether to proceed; re-add on regression: the sentence 'Relay every <needs_user_input> before doing anything else' to ORCHESTRATOR_CONSTRAINT

#### Code Intent

- **CI-M-005-001** `skills/scripts/skills/lib/workflow/cli.py::THINKING_EFFICIENCY`: The constant and its two comment lines are removed; mode_main's step-1 branch keeps only the Serena preamble injection with its router hand-off comment (H1). (refs: DL-003)
- **CI-M-005-002** `skills/scripts/skills/lib/workflow/cli.py::mode_main`: The body_parts assembly at step 1 appends the Serena preamble (unless dispatch_to is present) and nothing else before the actions (H1). (refs: DL-003)
- **CI-M-005-003** `skills/scripts/skills/planner/shared/builders.py::THINKING_EFFICIENCY`: The constant is removed; PEDANTIC_ENFORCEMENT is the first constant in the module (H1). (refs: DL-003)
- **CI-M-005-004** `skills/scripts/skills/planner/orchestrator/planner.py::format_output`: The import of THINKING_EFFICIENCY from skills.planner.shared.builders and the step == 1 block that appends it are removed; body_parts starts empty and receives the actions (H1). (refs: DL-003)
- **CI-M-005-005** `skills/scripts/skills/planner/orchestrator/executor.py::format_output`: Same change as planner.py: import and step == 1 block removed (H1). (refs: DL-003)
- **CI-M-005-006** `skills/scripts/skills/planner/shared/constraints.py::ORCHESTRATOR_CONSTRAINT`: The constant is four lines, joined with newlines: 'You are the ORCHESTRATOR: you delegate and never implement, so Read, Edit and Write are not used in this role; work reaches the codebase through Task tool dispatch.' / 'You are operating autonomously: the workflow is deterministic, so do not ask whether to proceed with the next step. For reversible actions that follow from the original request, proceed without asking.' / 'The user is reachable only through AskUserQuestion: use it when a sub-agent returns <needs_user_input> (relay the question, then reinvoke it fresh) or when a step tells you to gather missing context, and only for a decision the user must make.' / 'Your agents handle any issue a step raises; hand the issue to them instead of working around them.' Lines two and three land in the H6 commit; lines one and four replace the former role, agents and PROHIBITED/REQUIRED lines in the M11 commit. (refs: DL-014, DL-015)
- **CI-M-005-007** `skills/scripts/skills/planner/shared/constraints.py::ORCHESTRATOR_CONSTRAINT_EXTENDED`: The THINKING EFFICIENCY line, its example line and the blank line after them are removed (H1 commit). The SCRIPT-MODE DISPATCH block reads: 'SCRIPT-MODE DISPATCH: the Task prompt carries the invoke command and the context variable values, nothing else; the script gives the sub-agent its instructions, so added descriptions or goals compete with them.' (M11 commit). The constant stays ORCHESTRATOR_CONSTRAINT plus a blank line plus that block. (refs: DL-003, DL-015)

#### Code Changes

**CC-M-005-001** (skills/scripts/skills/lib/workflow/cli.py) - implements CI-M-005-001

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/cli.py
+++ b/skills/scripts/skills/lib/workflow/cli.py
@@ -22,15 +22,6 @@
     SERENA_READ_PREAMBLE,
 )
 from .types import UserInputResponse
-
-
-# Injected on step 1 only. Replaces the deleted xml_format_mandate.
-THINKING_EFFICIENCY = (
-    "THINKING EFFICIENCY:\n"
-    "  Max 5 words per step. Symbolic notation preferred.\n"
-    '  Good: "Patterns needed -> grep auth -> found 3"\n'
-    '  Bad: "For the patterns we need, let me search for auth..."'
-)
 
 
 def _compute_module_path(script_file: str) -> str:

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/cli.py
+++ b/skills/scripts/skills/lib/workflow/cli.py
@@ -5,6 +5,10 @@
 read, edit and docs variants based on the calling script's module path;
 router scripts that hand off to another script's step 1 are skipped
 so the preamble is not printed twice in the same sub-agent turn.
+
+Step 1 carries the Serena preamble and no thinking-length line. Thinking on the current models is
+adaptive and prose does not shorten it, and the notation examples in such a line bleed into the output
+register. Effort (agent frontmatter, or the dispatch effort line) is the control.
 
 Orchestrator scripts (planner.py, executor.py) never call mode_main() and
 never receive this preamble; they carry ORCHESTRATOR_CONSTRAINT

```


**CC-M-005-002** (skills/scripts/skills/lib/workflow/cli.py) - implements CI-M-005-002

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/cli.py
+++ b/skills/scripts/skills/lib/workflow/cli.py
@@ -140,9 +140,6 @@
     # Build body from actions list
     body_parts = []
     if parsed.step == 1:
-        body_parts.append(THINKING_EFFICIENCY)
-        body_parts.append("")
-
         # Router hand-offs (guidance carries dispatch_to) skip injection
         # here: the execute script's step 1 injects in the same sub-agent
         # turn, so injecting on both would print the preamble twice.

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/cli.py
+++ b/skills/scripts/skills/lib/workflow/cli.py
@@ -140,6 +140,8 @@
     # Build body from actions list
     body_parts = []
     if parsed.step == 1:
+        # Step 1 injects the Serena preamble only. A thinking-length instruction here would add tokens
+        # to every leaf script without shortening adaptive thinking.
         # Router hand-offs (guidance carries dispatch_to) skip injection
         # here: the execute script's step 1 injects in the same sub-agent
         # turn, so injecting on both would print the preamble twice.

```


**CC-M-005-003** (skills/scripts/skills/planner/shared/builders.py) - implements CI-M-005-003

**Code:**

```diff
--- a/skills/scripts/skills/planner/shared/builders.py
+++ b/skills/scripts/skills/planner/shared/builders.py
@@ -3,13 +3,6 @@
 Constants for static text, functions for parameterized output.
 """
 
-
-THINKING_EFFICIENCY = (
-    "THINKING EFFICIENCY:\n"
-    "  Max 5 words per step. Symbolic notation preferred.\n"
-    "  -> for implies | for alternatives ; for sequence\n"
-    '  Example: "QR failed -> route step 8 | iteration++"'
-)
 
 PEDANTIC_ENFORCEMENT = (
     "QR exists to catch problems BEFORE they reach production.\n"

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/shared/builders.py
+++ b/skills/scripts/skills/planner/shared/builders.py
@@ -1,6 +1,9 @@
 """Shared string builders for planner output.
 
 Constants for static text, functions for parameterized output.
+
+No thinking-length constant lives here: the orchestrator runs adaptive thinking, which prose does not
+shorten, so the step bodies printed by planner.py and executor.py carry no such preamble.
 """
 
 

```


**CC-M-005-004** (skills/scripts/skills/planner/orchestrator/planner.py) - implements CI-M-005-004

**Code:**

```diff
--- a/skills/scripts/skills/planner/orchestrator/planner.py
+++ b/skills/scripts/skills/planner/orchestrator/planner.py
@@ -35,7 +35,6 @@
 from skills.planner.shared.gates import GateResult
 from skills.planner.shared.qr.cli import add_qr_args
 from skills.planner.shared.resources import PlannerResourceProvider
-from skills.planner.shared.builders import THINKING_EFFICIENCY
 from skills.planner.shared.steps import (
     execute_dispatch_step as shared_execute_dispatch_step,
     qr_decompose_step as shared_qr_decompose_step,
@@ -380,9 +379,6 @@
         return f"Error: {guidance['error']}"
 
     body_parts = []
-    if step == 1:
-        body_parts.append(THINKING_EFFICIENCY)
-        body_parts.append("")
 
     for action in guidance["actions"]:
         body_parts.append(str(action))

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/orchestrator/planner.py
+++ b/skills/scripts/skills/planner/orchestrator/planner.py
@@ -379,6 +379,8 @@
         return f"Error: {guidance['error']}"
 
     body_parts = []
+    # Step text starts with the guidance actions; no thinking-length preamble precedes them because
+    # adaptive thinking is not shortened by prose.
 
     for action in guidance["actions"]:
         body_parts.append(str(action))

```


**CC-M-005-005** (skills/scripts/skills/planner/orchestrator/executor.py) - implements CI-M-005-005

**Code:**

```diff
--- a/skills/scripts/skills/planner/orchestrator/executor.py
+++ b/skills/scripts/skills/planner/orchestrator/executor.py
@@ -31,7 +31,6 @@
 from skills.planner.shared.gates import GateResult
 from skills.planner.shared.qr.cli import add_qr_args
 from skills.planner.shared.resources import get_mode_script_path
-from skills.planner.shared.builders import THINKING_EFFICIENCY
 from skills.planner.shared.constants import (
     EXECUTOR_TOTAL_STEPS,
     EXECUTOR_GATE_STEPS,
@@ -412,9 +411,6 @@
         return f"Error: {guidance['error']}"
 
     body_parts = []
-    if step == 1:
-        body_parts.append(THINKING_EFFICIENCY)
-        body_parts.append("")
 
     for action in guidance["actions"]:
         body_parts.append(str(action))

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/orchestrator/executor.py
+++ b/skills/scripts/skills/planner/orchestrator/executor.py
@@ -411,6 +411,8 @@
         return f"Error: {guidance['error']}"
 
     body_parts = []
+    # Step text starts with the guidance actions; no thinking-length preamble precedes them because
+    # adaptive thinking is not shortened by prose.
 
     for action in guidance["actions"]:
         body_parts.append(str(action))

```


**CC-M-005-006** (skills/scripts/skills/planner/shared/constraints.py) - implements CI-M-005-006

**Code:**

```diff
--- a/skills/scripts/skills/planner/shared/constraints.py
+++ b/skills/scripts/skills/planner/shared/constraints.py
@@ -5,9 +5,18 @@
 
 
 ORCHESTRATOR_CONSTRAINT = (
-    "You are the ORCHESTRATOR. You delegate, you never implement.\n"
-    "Your agents are highly capable. Trust them with ANY issue.\n"
-    "PROHIBITED: Read, Edit, Write tools. REQUIRED: Task tool dispatch only."
+    "You are the ORCHESTRATOR: you delegate and never implement, so Read, Edit "
+    "and Write are not used in this role; work reaches the codebase through "
+    "Task tool dispatch.\n"
+    "You are operating autonomously: the workflow is deterministic, so do not "
+    "ask whether to proceed with the next step. For reversible actions that "
+    "follow from the original request, proceed without asking.\n"
+    "The user is reachable only through AskUserQuestion: use it when a "
+    "sub-agent returns <needs_user_input> (relay the question, then reinvoke "
+    "it fresh) or when a step tells you to gather missing context, and only "
+    "for a decision the user must make.\n"
+    "Your agents handle any issue a step raises; hand the issue to them "
+    "instead of working around them."
 )
 
 ORCHESTRATOR_CONSTRAINT_EXTENDED = (

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/shared/constraints.py
+++ b/skills/scripts/skills/planner/shared/constraints.py
@@ -4,6 +4,13 @@
 """
 
 
+# Orchestrator-scoped autonomy. The sub-agent wording says the user cannot answer mid-task: true for a
+# sub-agent, whose only channel is the <needs_user_input> relay, and false for the main session, which
+# owns AskUserQuestion and relays every <needs_user_input> a sub-agent returns. Saying the user cannot
+# answer would make the orchestrator swallow relayed questions. This text gives the reason for not
+# asking (the workflow is deterministic) and names the one channel that remains.
+# Every line of the constant is plain register: a constant that is half emphatic and half plain sends
+# mixed signal.
 ORCHESTRATOR_CONSTRAINT = (
     "You are the ORCHESTRATOR: you delegate and never implement, so Read, Edit "
     "and Write are not used in this role; work reaches the codebase through "

```


**CC-M-005-007** (skills/scripts/skills/planner/shared/constraints.py) - implements CI-M-005-007

**Code:**

```diff
--- a/skills/scripts/skills/planner/shared/constraints.py
+++ b/skills/scripts/skills/planner/shared/constraints.py
@@ -22,12 +22,9 @@
 ORCHESTRATOR_CONSTRAINT_EXTENDED = (
     ORCHESTRATOR_CONSTRAINT + "\n"
     "\n"
-    "THINKING EFFICIENCY: Before dispatch, max 5 words internal reasoning.\n"
-    'Example thinking: "step 7 -> developer dispatch -> invoke"\n'
-    "\n"
-    "SCRIPT-MODE DISPATCH: Pass ONLY the invoke command and context var values.\n"
-    "DO NOT add task descriptions, goals, or any other text.\n"
-    "The script provides all instructions to the sub-agent."
+    "SCRIPT-MODE DISPATCH: the Task prompt carries the invoke command and the "
+    "context variable values, nothing else; the script gives the sub-agent its "
+    "instructions, so added descriptions or goals compete with them."
 )
 
 

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/shared/constraints.py
+++ b/skills/scripts/skills/planner/shared/constraints.py
@@ -19,6 +19,9 @@
     "instead of working around them."
 )
 
+# SCRIPT-MODE DISPATCH gives its reason: the script supplies the sub-agent's instructions, so extra task
+# text in the prompt competes with them. No thinking-length line is carried; adaptive thinking is not
+# shortened by prose.
 ORCHESTRATOR_CONSTRAINT_EXTENDED = (
     ORCHESTRATOR_CONSTRAINT + "\n"
     "\n"

```


### Milestone 6: Plain-text dispatch prompts: register and effort parameter

**Files**: skills/scripts/skills/lib/workflow/constants.py, skills/scripts/skills/lib/workflow/prompts/subagent.py, skills/scripts/skills/lib/workflow/prompts/__init__.py, skills/scripts/tests/test_dispatch_prompts.py

**Requirements**:

- SUB_AGENT_INVOKE keeps the working directory, the command, the copy-unchanged requirement and the first-action rule, each with its reason, and carries none of MANDATORY, VERBATIM, CRITICAL, IMMEDIATELY (M11)
- PARALLEL_CONSTRAINT is the one-message rule with the count and its reason; no FORBIDDEN or MUST (M11)
- TEMPLATE_DISPATCH_TEMPLATE and ROSTER_DISPATCH_TEMPLATE reference the INVOKE BLOCK by its new name and explain why it is copied unchanged (M11)
- EFFORT_LEVELS = ('low', 'medium', 'high', 'xhigh', 'max') is defined in lib/workflow/constants.py under its own section header; prompts/subagent.py imports it and the prompts package re-exports it (M13, DL-004)
- TASK_TOOL_INSTRUCTION lists an effort parameter; task_tool_instruction, subagent_dispatch, template_dispatch and roster_dispatch accept effort: str | None = None and render 'omit (agent default)' when None; an unknown effort raises ValueError naming the levels (M13)
- SUBAGENT_RETURN_BUDGET no longer exists in constants.py (M8)
- The run_in_background rule in TASK_TOOL_INSTRUCTION is unchanged (L2 out of scope)
- Three commits: M11 (subagent.py register), M8 (constants.py budget deletion), M13 (constants.py EFFORT_LEVELS, subagent.py effort, __init__.py export, tests)

**Acceptance Criteria**:

- subagent_dispatch('general-purpose', 'python3 -m x --step 1') output contains 'Working directory:', 'Command: python3 -m x --step 1', the copy-unchanged sentence and the first-action sentence, and contains none of 'MANDATORY', 'VERBATIM', 'CRITICAL', 'FORBIDDEN', 'IMMEDIATELY'
- roster_dispatch(..., agents=[a, b, c]) output contains 'Send all 3 Task calls in this one response' and 'effort: omit (agent default)'; with effort='low' it contains 'effort: low'; with effort='turbo' it raises ValueError
- template_dispatch and subagent_dispatch show the same effort behavior; from skills.lib.workflow.prompts import EFFORT_LEVELS and from skills.lib.workflow.constants import EFFORT_LEVELS both succeed and are the same object
- python3 -c 'import skills.lib.workflow.constants as k; assert not hasattr(k, "SUBAGENT_RETURN_BUDGET")' exits 0 from skills/scripts; grep -rn 'SUBAGENT_RETURN_BUDGET' skills/scripts/skills returns nothing
- every existing caller (planner steps.py, codebase_analysis, deepthink, arxiv_to_md) runs unchanged: cd skills/scripts && uvx --with pydantic --with hypothesis pytest tests/ -v passes including test_impl_docs_dispatch_is_single_writer ('PARALLEL' absent from the single dispatch)

**Tests**:

- unit: tests/test_dispatch_prompts.py, scenarios: normal (invoke block fields present, parallel line names the count, effort line rendered for each of three builders); edge (effort None renders omit line; count 1 roster still renders the one-message line); error (ValueError for an effort outside EFFORT_LEVELS, message lists the levels; register tokens absent from all three builders' output)
- manual (probe P1, group C, DL-010): one planner run on the fixed task; observe that every dispatched sub-agent's first tool call is the Bash invoke command and that parallel QR dispatches arrive in one message; re-add on regression: the sentence 'The sub-agent's first tool call is this command' to SUB_AGENT_INVOKE, or 'one message, not one call per message' to PARALLEL_CONSTRAINT

#### Code Intent

- **CI-M-006-014** `skills/scripts/skills/lib/workflow/constants.py::EFFORT_LEVELS`: A new section '# Effort Constants' after the HITL constants defines EFFORT_LEVELS = ('low', 'medium', 'high', 'xhigh', 'max') with a comment that these are the Task tool and agent-frontmatter effort values Claude Code accepts, and that both dispatch layers import this tuple so neither imports the other (M13). (refs: DL-004)
- **CI-M-005-008** `skills/scripts/skills/lib/workflow/constants.py::SUBAGENT_RETURN_BUDGET`: The constant and its 'Subagent Return Constants' section header are removed; HITL constants are followed by the State File constants (M8). (refs: DL-005)
- **CI-M-006-001** `skills/scripts/skills/lib/workflow/prompts/subagent.py::EFFORT_LEVELS`: The CONFIGURATION section imports EFFORT_LEVELS from skills.lib.workflow.constants (the tuple is defined there, CI-M-006-014) and does not define its own copy (M13). (refs: DL-004)
- **CI-M-006-002** `skills/scripts/skills/lib/workflow/prompts/subagent.py::TASK_TOOL_INSTRUCTION`: The parameter list gains '  - effort: {effort_param}' after the model line; the run_in_background lines stay as they are (M13). (refs: DL-004)
- **CI-M-006-003** `skills/scripts/skills/lib/workflow/prompts/subagent.py::SUB_AGENT_INVOKE`: Text: 'INVOKE BLOCK - copy into the agent's prompt unchanged:' then the equals rule, then 'First action: run this command with the Bash tool before anything else. The script output carries your instructions.', blank line, 'Working directory: {working_dir}', 'Command: {cmd}', the equals rule, then 'Copy the block unchanged, including the first-action sentence: the sub-agent runs the command as its first action because the script carries its instructions.' (M11). (refs: DL-006)
- **CI-M-006-004** `skills/scripts/skills/lib/workflow/prompts/subagent.py::PARALLEL_CONSTRAINT`: Text: 'PARALLEL EXECUTION:' then '    Send all {count} Task calls in this one response; none depends on another's result.' then '    One message containing Task call 1 through Task call {count}, not one call per message.' (M11). (refs: DL-006)
- **CI-M-006-005** `skills/scripts/skills/lib/workflow/prompts/subagent.py::TEMPLATE_DISPATCH_TEMPLATE`: The per-agent parameter list reads '  - model: {model_display}', '  - effort: {effort_display}', '  - prompt: Task description + the INVOKE BLOCK, copied unchanged'; PROMPT CONSTRUCTION RULES read '  - The INVOKE BLOCK appears unchanged in each prompt, including its first-action sentence' and '  - It is not reduced to Working directory / Command lines: the sub-agent keys on the first-action sentence to run the command' (M11, M13). (refs: DL-006, DL-004)
- **CI-M-006-006** `skills/scripts/skills/lib/workflow/prompts/subagent.py::ROSTER_DISPATCH_TEMPLATE`: Same parameter list and PROMPT CONSTRUCTION RULES as TEMPLATE_DISPATCH_TEMPLATE, with '  - prompt: Shared context + agent's unique task + the INVOKE BLOCK, copied unchanged' (M11, M13). (refs: DL-006, DL-004)
- **CI-M-006-007** `skills/scripts/skills/lib/workflow/prompts/subagent.py::task_tool_instruction`: Signature task_tool_instruction(agent_type: str, model: str | None, effort: str | None = None); validates effort against EFFORT_LEVELS (ValueError 'effort must be one of low, medium, high, xhigh, max' when not None and not a member); effort_param is the value or 'omit (agent default)' (M13). (refs: DL-004)
- **CI-M-006-008** `skills/scripts/skills/lib/workflow/prompts/subagent.py::subagent_dispatch`: Gains effort: str | None = None, passed to task_tool_instruction; docstring lists the levels (M13). (refs: DL-004)
- **CI-M-006-009** `skills/scripts/skills/lib/workflow/prompts/subagent.py::template_dispatch`: Gains effort: str | None = None; validates like task_tool_instruction; effort_display is the value or 'omit (agent default)' and fills the template (M13). (refs: DL-004)
- **CI-M-006-010** `skills/scripts/skills/lib/workflow/prompts/subagent.py::roster_dispatch`: Gains effort: str | None = None with the same validation and display (M13). (refs: DL-004)
- **CI-M-006-011** `skills/scripts/skills/lib/workflow/prompts/subagent.py::__all__`: Exports EFFORT_LEVELS (the imported name) under a '# Configuration' comment ahead of the building blocks; parallel_constraint's docstring reads 'One-message dispatch rule for multiple agents.' (M11, M13). (refs: DL-004)
- **CI-M-006-012** `skills/scripts/skills/lib/workflow/prompts/__init__.py`: Imports EFFORT_LEVELS from .subagent (which imports it from skills.lib.workflow.constants) and re-exports it in __all__ under a '# Configuration' comment, so leaf scripts keep one import surface (M13). (refs: DL-004)
- **CI-M-006-013** `skills/scripts/tests/test_dispatch_prompts.py`: Module testing skills.lib.workflow.prompts.subagent: invoke-block fields and sentences; parallel line with count; effort rendering (value, None, invalid) across subagent_dispatch, template_dispatch, roster_dispatch; register tokens absent; EFFORT_LEVELS importable from the package (M11, M13). (refs: DL-006, DL-004)

#### Code Changes

**CC-M-006-001** (skills/scripts/skills/lib/workflow/constants.py) - implements CI-M-005-008

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/constants.py
+++ b/skills/scripts/skills/lib/workflow/constants.py
@@ -34,28 +34,6 @@
   - Which ORM? -> Depends on database choice
   -> TWO separate AskUserQuestion calls
 </hitl_efficiency>
-"""
-
-
-# =============================================================================
-# Subagent Return Constants
-# =============================================================================
-
-SUBAGENT_RETURN_BUDGET = """\
-<return_budget>
-TOKEN BUDGET (ENFORCED):
-  - Total return: MAX 1500 tokens
-  - Per section: MAX 500 tokens
-  - Per finding/item: MAX 50 tokens
-
-COMPRESSION STYLE:
-  VERBOSE: 'The module implements a factory pattern that creates service
-           instances, enabling dependency injection and testability...'
-  DRAFT:   'Factory pattern -> DI + testability'
-
-If findings exceed budget, OMIT low-relevance items.
-Write detailed content to FILES, return only status + metadata.
-</return_budget>
 """
 
 

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/constants.py
+++ b/skills/scripts/skills/lib/workflow/constants.py
@@ -2,6 +2,10 @@
 
 QR-related constants are defined here in the lib layer so that
 formatters can use them without creating a dependency on planner.
+
+Sub-agent return sizing has no constant here. The orchestrator-context concern behind return caps is
+stated where a script dispatches: write detail to files, return status and metadata, drop low-relevance
+items before shortening high-relevance ones. Numeric per-item caps starve reasoning on current models.
 """
 
 
@@ -44,6 +48,10 @@
 # Effort values the Task tool and agent frontmatter accept in Claude Code. Both
 # dispatch layers (prompts/subagent.py and ast/dispatch.py) import this tuple
 # so neither imports the other.
+# The set is closed: the Task tool accepts exactly these five values, so any other value would fail at the
+# tool call, far from where it was written. Both dispatch layers reject it when the dispatch is built.
+# None (the parameter default everywhere) means the agent's frontmatter effort applies; dispatch text then
+# tells the orchestrator to omit the parameter.
 EFFORT_LEVELS = ("low", "medium", "high", "xhigh", "max")
 
 

```


**CC-M-006-002** (skills/scripts/skills/lib/workflow/constants.py) - implements CI-M-006-014

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/constants.py
+++ b/skills/scripts/skills/lib/workflow/constants.py
@@ -35,6 +35,16 @@
   -> TWO separate AskUserQuestion calls
 </hitl_efficiency>
 """
+
+
+# =============================================================================
+# Effort Constants
+# =============================================================================
+
+# Effort values the Task tool and agent frontmatter accept in Claude Code. Both
+# dispatch layers (prompts/subagent.py and ast/dispatch.py) import this tuple
+# so neither imports the other.
+EFFORT_LEVELS = ("low", "medium", "high", "xhigh", "max")
 
 
 # =============================================================================

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/constants.py
+++ b/skills/scripts/skills/lib/workflow/constants.py
@@ -40,6 +40,9 @@
 # =============================================================================
 # Effort Constants
 # =============================================================================
+# Effort is the primary cost lever on current models: it sets how much the model thinks per turn, which
+# prose cannot do. It is data in the lib layer because the plain-text and AST dispatch layers are sibling
+# packages that must not import each other.
 
 # Effort values the Task tool and agent frontmatter accept in Claude Code. Both
 # dispatch layers (prompts/subagent.py and ast/dispatch.py) import this tuple

```


**CC-M-006-003** (skills/scripts/skills/lib/workflow/prompts/subagent.py) - implements CI-M-006-001

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -15,6 +15,8 @@
 # ============================================================================
 # CONFIGURATION
 # ============================================================================
+
+from skills.lib.workflow.constants import EFFORT_LEVELS
 
 # subagent.py -> prompts -> workflow -> lib -> skills -> scripts
 SKILLS_DIR = Path(__file__).resolve().parent.parent.parent.parent.parent

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -16,6 +16,8 @@
 # CONFIGURATION
 # ============================================================================
 
+# The valid efforts are defined in lib/workflow/constants.py: this package and the AST dispatch package are
+# siblings, and sharing the tuple through the lib layer keeps either from importing the other.
 from skills.lib.workflow.constants import EFFORT_LEVELS
 
 # subagent.py -> prompts -> workflow -> lib -> skills -> scripts

```


**CC-M-006-004** (skills/scripts/skills/lib/workflow/prompts/subagent.py) - implements CI-M-006-002

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -33,6 +33,7 @@
 Task tool parameters:
   - subagent_type: {agent_type}
   - model: {model_param}
+  - effort: {effort_param}
   - prompt: Include the task and invoke command below
   - run_in_background: NEVER set this. Always omit or set false.
     Background agents return full session transcripts via TaskOutput,

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -27,6 +27,8 @@
 # ============================================================================
 # Building block templates used by multiple dispatch patterns
 
+# The effort line always renders, with 'omit (agent default)' when unset, so an effort passed in an earlier
+# dispatch is not carried into this one.
 TASK_TOOL_INSTRUCTION = """\
 ACTION: Use the Task tool to spawn this agent.
 

```


**CC-M-006-005** (skills/scripts/skills/lib/workflow/prompts/subagent.py) - implements CI-M-006-003

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -41,16 +41,14 @@
     only the agent's final text response."""
 
 SUB_AGENT_INVOKE = """\
-MANDATORY INVOKE BLOCK - Copy VERBATIM into the agent's prompt:
+INVOKE BLOCK - copy into the agent's prompt unchanged:
 ================================================================================
-FIRST ACTION REQUIRED: Run this command via Bash tool before any other response.
-Do NOT skip. Do NOT produce analysis first. Execute this command IMMEDIATELY.
+First action: run this command with the Bash tool before anything else. The script output carries your instructions.
 
 Working directory: {working_dir}
 Command: {cmd}
 ================================================================================
-CRITICAL: Copy the block above EXACTLY. Do not paraphrase or summarize.
-The subagent needs "FIRST ACTION REQUIRED" to know it must run the command."""
+Copy the block unchanged, including the first-action sentence: the sub-agent runs the command as its first action because the script carries its instructions."""
 
 PARALLEL_CONSTRAINT = """\
 PARALLEL EXECUTION (MANDATORY):

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -40,6 +40,10 @@
     flooding the orchestrator context window. Foreground agents return
     only the agent's final text response."""
 
+# Fragile bridge: the sub-agent must run this command first because the script output carries its
+# instructions. Every requirement stays (working directory, command, copy-unchanged, first-action
+# sentence) and each carries its reason. Capitalised emphasis is dropped: current models follow a plain
+# statement with a reason and turn rigid under shouting. test_dispatch_prompts.py pins the requirements.
 SUB_AGENT_INVOKE = """\
 INVOKE BLOCK - copy into the agent's prompt unchanged:
 ================================================================================

```


**CC-M-006-006** (skills/scripts/skills/lib/workflow/prompts/subagent.py) - implements CI-M-006-004

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -51,17 +51,9 @@
 Copy the block unchanged, including the first-action sentence: the sub-agent runs the command as its first action because the script carries its instructions."""
 
 PARALLEL_CONSTRAINT = """\
-PARALLEL EXECUTION (MANDATORY):
-    You MUST dispatch ALL {count} agents in ONE assistant message.
-    Send exactly {count} Task tool calls together.
-
-    CORRECT:
-        [ONE message with Task call 1, Task call 2, ... Task call N]
-
-    WRONG:
-        [Message with Task call 1] -> [wait] -> [Message with Task call 2]
-
-    FORBIDDEN: Waiting for any agent before dispatching the next."""
+PARALLEL EXECUTION:
+    Send all {count} Task calls in this one response; none depends on another's result.
+    One message containing Task call 1 through Task call {count}, not one call per message."""
 
 
 # ============================================================================

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -50,6 +50,8 @@
 ================================================================================
 Copy the block unchanged, including the first-action sentence: the sub-agent runs the command as its first action because the script carries its instructions."""
 
+# Task calls issued in separate messages run one after another, so the one-message requirement and the
+# count stay. A single batching sentence with the independence reason is enough for current models.
 PARALLEL_CONSTRAINT = """\
 PARALLEL EXECUTION:
     Send all {count} Task calls in this one response; none depends on another's result.

```


**CC-M-006-007** (skills/scripts/skills/lib/workflow/prompts/subagent.py) - implements CI-M-006-005

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -86,12 +86,12 @@
 For EACH agent below, use Task tool with:
   - subagent_type: {agent_type}
   - model: {model_display}
-  - prompt: Task description + MANDATORY INVOKE BLOCK (copy exactly as shown)
+  - effort: {effort_display}
+  - prompt: Task description + the INVOKE BLOCK, copied unchanged
 
 PROMPT CONSTRUCTION RULES:
-  - The MANDATORY INVOKE BLOCK must appear VERBATIM in each prompt
-  - DO NOT reduce it to just "Working directory: X / Command: Y"
-  - The subagent needs "FIRST ACTION REQUIRED" to execute the command
+  - The INVOKE BLOCK appears unchanged in each prompt, including its first-action sentence
+  - It is not reduced to Working directory / Command lines: the sub-agent keys on the first-action sentence to run the command
 
 {instruction_section}AGENTS:
 {agents_section}

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -77,6 +77,8 @@
 
 # --- TEMPLATE DISPATCH (Parallel, Variable Substitution) --------------------
 
+# The prompt rules restate why the invoke block is copied whole: the sub-agent keys on the first-action
+# sentence to run the command, and a reduced Working directory / Command pair loses that signal.
 TEMPLATE_DISPATCH_TEMPLATE = """\
 DISPATCH {count} PARALLEL AGENTS
 ================================

```


**CC-M-006-008** (skills/scripts/skills/lib/workflow/prompts/subagent.py) - implements CI-M-006-006

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -115,12 +115,12 @@
 For EACH agent below, use Task tool with:
   - subagent_type: {agent_type}
   - model: {model_display}
-  - prompt: Shared context + agent's unique task + MANDATORY INVOKE BLOCK (copy exactly)
+  - effort: {effort_display}
+  - prompt: Shared context + agent's unique task + the INVOKE BLOCK, copied unchanged
 
 PROMPT CONSTRUCTION RULES:
-  - The MANDATORY INVOKE BLOCK must appear VERBATIM in each prompt
-  - DO NOT reduce it to just "Working directory: X / Command: Y"
-  - The subagent needs "FIRST ACTION REQUIRED" to execute the command
+  - The INVOKE BLOCK appears unchanged in each prompt, including its first-action sentence
+  - It is not reduced to Working directory / Command lines: the sub-agent keys on the first-action sentence to run the command
 
 {instruction_section}{shared_context_section}AGENTS:
 {agents_section}

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -106,6 +106,8 @@
 
 # --- ROSTER DISPATCH (Parallel, Unique Tasks) -------------------------------
 
+# Same invoke-block rule as the template dispatch; the shared context is repeated in every agent's prompt
+# because the agents do not see each other's prompts.
 ROSTER_DISPATCH_TEMPLATE = """\
 DISPATCH {count} PARALLEL AGENTS
 ================================

```


**CC-M-006-009** (skills/scripts/skills/lib/workflow/prompts/subagent.py) - implements CI-M-006-007

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -140,10 +140,31 @@
 
 # --- Building block functions -----------------------------------------------
 
-def task_tool_instruction(agent_type: str, model: str | None) -> str:
+def _effort_display(effort: str | None) -> str:
+    """Validate effort and return its Task tool display value.
+
+    Raises:
+        ValueError: If effort is set and not in EFFORT_LEVELS
+    """
+    if effort is None:
+        return "omit (agent default)"
+    if effort not in EFFORT_LEVELS:
+        raise ValueError(f"effort must be one of {', '.join(EFFORT_LEVELS)}")
+    return effort
+
+
+def task_tool_instruction(
+    agent_type: str,
+    model: str | None,
+    effort: str | None = None,
+) -> str:
     """Tell main agent how to spawn sub-agent via Task tool."""
     model_param = model if model else "omit (use default)"
-    return TASK_TOOL_INSTRUCTION.format(agent_type=agent_type, model_param=model_param)
+    return TASK_TOOL_INSTRUCTION.format(
+        agent_type=agent_type,
+        model_param=model_param,
+        effort_param=_effort_display(effort),
+    )
 
 
 def sub_agent_invoke(cmd: str) -> str:

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -143,6 +143,10 @@
 def _effort_display(effort: str | None) -> str:
     """Validate effort and return its Task tool display value.
 
+    None renders as an explicit omit line rather than as nothing: silence lets the orchestrator reuse an
+    effort from an earlier dispatch. The valid set is closed because the Task tool accepts exactly
+    EFFORT_LEVELS.
+
     Raises:
         ValueError: If effort is set and not in EFFORT_LEVELS
     """
@@ -158,7 +162,10 @@
     model: str | None,
     effort: str | None = None,
 ) -> str:
-    """Tell main agent how to spawn sub-agent via Task tool."""
+    """Tell main agent how to spawn sub-agent via Task tool.
+
+    effort None renders "omit (agent default)"; any other value must be in EFFORT_LEVELS.
+    """
     model_param = model if model else "omit (use default)"
     return TASK_TOOL_INSTRUCTION.format(
         agent_type=agent_type,

```


**CC-M-006-010** (skills/scripts/skills/lib/workflow/prompts/subagent.py) - implements CI-M-006-008

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -184,6 +184,7 @@
     command: str,
     prompt: str = "",
     model: str | None = None,
+    effort: str | None = None,
 ) -> str:
     """Generate prompt for single sub-agent dispatch.
 
@@ -192,6 +193,7 @@
         command: Shell command sub-agent must run after spawning
         prompt: Optional task description for sub-agent
         model: Optional model override ("haiku", "sonnet", "opus", "fable")
+        effort: Optional effort override ("low", "medium", "high", "xhigh", "max")
 
     Returns:
         Complete dispatch prompt as plain text
@@ -199,7 +201,7 @@
     task_section = prompt if prompt else "(No additional task - agent follows invoke command)"
 
     return SUBAGENT_TEMPLATE.format(
-        task_tool_block=task_tool_instruction(agent_type, model),
+        task_tool_block=task_tool_instruction(agent_type, model, effort),
         task_section=task_section,
         invoke_block=sub_agent_invoke(command),
     )

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -194,6 +194,7 @@
         prompt: Optional task description for sub-agent
         model: Optional model override ("haiku", "sonnet", "opus", "fable")
         effort: Optional effort override ("low", "medium", "high", "xhigh", "max")
+            None omits the parameter (agent default).
 
     Returns:
         Complete dispatch prompt as plain text

```


**CC-M-006-011** (skills/scripts/skills/lib/workflow/prompts/subagent.py) - implements CI-M-006-009

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -214,6 +214,7 @@
     command: str,
     model: str | None = None,
     instruction: str | None = None,
+    effort: str | None = None,
 ) -> str:
     """Generate prompt for parallel dispatch with variable substitution.
 
@@ -227,12 +228,15 @@
         command: Command template with $var placeholders
         model: Optional model override for all agents
         instruction: Optional instruction text
+        effort: Optional effort override for all agents ("low", "medium",
+            "high", "xhigh", "max")
 
     Returns:
         Complete dispatch prompt with expanded agent entries
 
     Raises:
         KeyError: If template contains $var not present in target dict
+        ValueError: If effort is not one of EFFORT_LEVELS
     """
     expanded = []
     for t in targets:
@@ -243,6 +247,7 @@
 
     count = len(expanded)
     model_display = model if model else "default (omit parameter)"
+    effort_display = _effort_display(effort)
     instruction_section = f"NOTE: {instruction}\n\n" if instruction else ""
 
     agents_lines = []
@@ -257,6 +262,7 @@
         count=count,
         agent_type=agent_type,
         model_display=model_display,
+        effort_display=effort_display,
         parallel_block=parallel_constraint(count),
         instruction_section=instruction_section,
         agents_section="\n\n".join(agents_lines),

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -230,6 +230,7 @@
         instruction: Optional instruction text
         effort: Optional effort override for all agents ("low", "medium",
             "high", "xhigh", "max")
+            None omits the parameter (agent default).
 
     Returns:
         Complete dispatch prompt with expanded agent entries

```


**CC-M-006-012** (skills/scripts/skills/lib/workflow/prompts/subagent.py) - implements CI-M-006-010

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -276,6 +276,7 @@
     shared_context: str = "",
     model: str | None = None,
     instruction: str | None = None,
+    effort: str | None = None,
 ) -> str:
     """Generate prompt for parallel dispatch with unique tasks per agent.
 
@@ -289,12 +290,18 @@
         shared_context: Optional context included in every agent's prompt
         model: Optional model override for all agents
         instruction: Optional instruction text
+        effort: Optional effort override for all agents ("low", "medium",
+            "high", "xhigh", "max")
 
     Returns:
         Complete dispatch prompt with agent entries
+
+    Raises:
+        ValueError: If effort is not one of EFFORT_LEVELS
     """
     count = len(agents)
     model_display = model if model else "default (omit parameter)"
+    effort_display = _effort_display(effort)
     instruction_section = f"NOTE: {instruction}\n\n" if instruction else ""
     shared_context_section = f"SHARED CONTEXT (include in every agent's prompt):\n{shared_context}\n\n" if shared_context else ""
 
@@ -310,6 +317,7 @@
         count=count,
         agent_type=agent_type,
         model_display=model_display,
+        effort_display=effort_display,
         parallel_block=parallel_constraint(count),
         instruction_section=instruction_section,
         shared_context_section=shared_context_section,

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -292,6 +292,7 @@
         instruction: Optional instruction text
         effort: Optional effort override for all agents ("low", "medium",
             "high", "xhigh", "max")
+            None omits the parameter (agent default).
 
     Returns:
         Complete dispatch prompt with agent entries

```


**CC-M-006-013** (skills/scripts/skills/lib/workflow/prompts/subagent.py) - implements CI-M-006-011

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -173,7 +173,7 @@
 
 
 def parallel_constraint(count: int) -> str:
-    """Enforce MANDATORY_PARALLEL execution for multiple agents."""
+    """One-message dispatch rule for multiple agents."""
     return PARALLEL_CONSTRAINT.format(count=count)
 
 
@@ -326,6 +326,8 @@
 
 
 __all__ = [
+    # Configuration
+    "EFFORT_LEVELS",
     # Building blocks
     "task_tool_instruction",
     "sub_agent_invoke",

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/subagent.py
+++ b/skills/scripts/skills/lib/workflow/prompts/subagent.py
@@ -173,7 +173,10 @@
 
 
 def parallel_constraint(count: int) -> str:
-    """One-message dispatch rule for multiple agents."""
+    """One-message dispatch rule for multiple agents.
+
+    The Task calls are independent, so issuing them together lets them run concurrently.
+    """
     return PARALLEL_CONSTRAINT.format(count=count)
 
 
@@ -327,6 +330,7 @@
 
 __all__ = [
     # Configuration
+    # EFFORT_LEVELS is exported so scripts validate against the vocabulary the builders enforce.
     "EFFORT_LEVELS",
     # Building blocks
     "task_tool_instruction",

```


**CC-M-006-014** (skills/scripts/skills/lib/workflow/prompts/__init__.py) - implements CI-M-006-012

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/__init__.py
+++ b/skills/scripts/skills/lib/workflow/prompts/__init__.py
@@ -4,6 +4,8 @@
 """
 
 from skills.lib.workflow.prompts.subagent import (
+    # Configuration
+    EFFORT_LEVELS,
     # Building blocks
     task_tool_instruction,
     sub_agent_invoke,
@@ -35,6 +37,8 @@
 # Renaming a name listed here requires updating its importers (cli.py, leaf
 # scripts, tests) in the same change.
 __all__ = [
+    # Configuration
+    "EFFORT_LEVELS",
     # Building blocks
     "task_tool_instruction",
     "sub_agent_invoke",

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/__init__.py
+++ b/skills/scripts/skills/lib/workflow/prompts/__init__.py
@@ -5,6 +5,7 @@
 
 from skills.lib.workflow.prompts.subagent import (
     # Configuration
+    # EFFORT_LEVELS is re-exported so leaf scripts that pick an effort per dispatch import it from here.
     EFFORT_LEVELS,
     # Building blocks
     task_tool_instruction,

```


**CC-M-006-015** (skills/scripts/tests/test_dispatch_prompts.py) - implements CI-M-006-013

**Code:**

```diff
--- /dev/null
+++ b/skills/scripts/tests/test_dispatch_prompts.py
@@ -0,0 +1,92 @@
+"""Tests for the plain-text dispatch prompts in skills.lib.workflow.prompts.subagent.
+
+Covers the invoke block fields and sentences, the one-message parallel rule,
+effort rendering across the three dispatch functions, and the absence of the
+register tokens the prompts no longer use. The tests import the package
+surface leaf scripts use, so the EFFORT_LEVELS re-export is checked too.
+"""
+
+import pytest
+
+from skills.lib.workflow import constants
+from skills.lib.workflow.prompts import (
+    EFFORT_LEVELS,
+    parallel_constraint,
+    roster_dispatch,
+    sub_agent_invoke,
+    subagent_dispatch,
+    task_tool_instruction,
+    template_dispatch,
+)
+
+CMD = "python3 -m skills.x.y --step 1"
+REGISTER_TOKENS = ("MANDATORY", "VERBATIM", "CRITICAL", "IMMEDIATELY", "FORBIDDEN", "MUST")
+OMIT = "omit (agent default)"
+
+
+def _all_dispatches(effort):
+    return [
+        subagent_dispatch("general-purpose", CMD, effort=effort),
+        template_dispatch(
+            "general-purpose", "Explore $n", [{"n": "a"}, {"n": "b"}],
+            "python3 -m skills.x.y --n $n", effort=effort,
+        ),
+        roster_dispatch("general-purpose", ["one", "two"], CMD, effort=effort),
+    ]
+
+
+def test_effort_levels_come_from_constants():
+    assert EFFORT_LEVELS is constants.EFFORT_LEVELS
+    assert EFFORT_LEVELS == ("low", "medium", "high", "xhigh", "max")
+
+
+def test_invoke_block_fields_and_sentences():
+    out = sub_agent_invoke(CMD)
+    assert "Working directory:" in out
+    assert f"Command: {CMD}" in out
+    assert "First action: run this command with the Bash tool before anything else." in out
+    assert "including the first-action sentence" in out
+
+
+def test_parallel_constraint_names_count_in_one_message():
+    out = parallel_constraint(3)
+    assert "Send all 3 Task calls in this one response" in out
+    assert "One message containing Task call 1 through Task call 3" in out
+
+
+@pytest.mark.parametrize("effort", EFFORT_LEVELS)
+def test_effort_value_rendered_by_every_dispatch(effort):
+    assert f"effort: {effort}" in task_tool_instruction("general-purpose", None, effort)
+    for out in _all_dispatches(effort):
+        assert f"effort: {effort}" in out
+
+
+def test_unset_effort_renders_omit_by_every_dispatch():
+    assert f"effort: {OMIT}" in task_tool_instruction("general-purpose", None)
+    for out in _all_dispatches(None):
+        assert f"effort: {OMIT}" in out
+
+
+def test_invalid_effort_raises_naming_the_levels():
+    expected = "effort must be one of low, medium, high, xhigh, max"
+    with pytest.raises(ValueError, match=expected):
+        task_tool_instruction("general-purpose", None, "turbo")
+    with pytest.raises(ValueError, match=expected):
+        subagent_dispatch("general-purpose", CMD, effort="turbo")
+    with pytest.raises(ValueError, match=expected):
+        template_dispatch("general-purpose", "t $n", [{"n": "a"}], "c $n", effort="turbo")
+    with pytest.raises(ValueError, match=expected):
+        roster_dispatch("general-purpose", ["one"], CMD, effort="turbo")
+
+
+def test_run_in_background_rule_is_unchanged():
+    assert "run_in_background: NEVER set this." in task_tool_instruction("general-purpose", None)
+
+
+def test_register_tokens_absent_from_prompt_blocks():
+    blocks = [sub_agent_invoke(CMD), parallel_constraint(2)]
+    for out in _all_dispatches(None):
+        blocks.append(out.split("AGENTS:")[0] if "AGENTS:" in out else out)
+    for block in blocks:
+        for token in REGISTER_TOKENS:
+            assert token not in block, f"{token!r} found in prompt block"

```

**Documentation:**

```diff
--- a/skills/scripts/tests/test_dispatch_prompts.py
+++ b/skills/scripts/tests/test_dispatch_prompts.py
@@ -20,11 +20,18 @@
 )
 
 CMD = "python3 -m skills.x.y --step 1"
+# Emphatic tokens that signal pressure. Their absence from rendered blocks keeps the plain register in
+# place; the requirements the old emphasis carried are pinned by the tests below.
 REGISTER_TOKENS = ("MANDATORY", "VERBATIM", "CRITICAL", "IMMEDIATELY", "FORBIDDEN", "MUST")
 OMIT = "omit (agent default)"
 
 
 def _all_dispatches(effort):
+    """Render the three dispatch functions with the same effort.
+
+    Every dispatch variant must treat effort identically, so tests iterate this list
+    instead of naming one function.
+    """
     return [
         subagent_dispatch("general-purpose", CMD, effort=effort),
         template_dispatch(
@@ -36,11 +43,18 @@
 
 
 def test_effort_levels_come_from_constants():
+    """The package re-exports the constants tuple itself, so both dispatch layers share one
+    vocabulary; the literal pins the five values the Task tool accepts.
+    """
     assert EFFORT_LEVELS is constants.EFFORT_LEVELS
     assert EFFORT_LEVELS == ("low", "medium", "high", "xhigh", "max")
 
 
 def test_invoke_block_fields_and_sentences():
+    """The invoke block keeps what makes the sub-agent run the command first: working
+    directory, command, the first-action sentence and the copy-unchanged sentence. Rewording
+    may change tone but must keep each.
+    """
     out = sub_agent_invoke(CMD)
     assert "Working directory:" in out
     assert f"Command: {CMD}" in out
@@ -49,6 +63,9 @@
 
 
 def test_parallel_constraint_names_count_in_one_message():
+    """The parallel rule keeps the dispatch count and the one-message requirement; Task calls
+    issued in separate messages run sequentially.
+    """
     out = parallel_constraint(3)
     assert "Send all 3 Task calls in this one response" in out
     assert "One message containing Task call 1 through Task call 3" in out
@@ -56,18 +73,26 @@
 
 @pytest.mark.parametrize("effort", EFFORT_LEVELS)
 def test_effort_value_rendered_by_every_dispatch(effort):
+    """Every valid level renders as an explicit effort line in every dispatch variant.
+    """
     assert f"effort: {effort}" in task_tool_instruction("general-purpose", None, effort)
     for out in _all_dispatches(effort):
         assert f"effort: {effort}" in out
 
 
 def test_unset_effort_renders_omit_by_every_dispatch():
+    """An unset effort renders an explicit omit line in every variant, so an effort set in an
+    earlier step does not carry forward.
+    """
     assert f"effort: {OMIT}" in task_tool_instruction("general-purpose", None)
     for out in _all_dispatches(None):
         assert f"effort: {OMIT}" in out
 
 
 def test_invalid_effort_raises_naming_the_levels():
+    """Each builder rejects an effort outside EFFORT_LEVELS and names the valid set, so a typo
+    fails where the dispatch is built.
+    """
     expected = "effort must be one of low, medium, high, xhigh, max"
     with pytest.raises(ValueError, match=expected):
         task_tool_instruction("general-purpose", None, "turbo")
@@ -80,10 +105,17 @@
 
 
 def test_run_in_background_rule_is_unchanged():
+    """Guards the one emphatic rule that stays: a background agent returns its full session
+    transcript through TaskOutput, so the rule is a harness constraint with a stated reason,
+    not register.
+    """
     assert "run_in_background: NEVER set this." in task_tool_instruction("general-purpose", None)
 
 
 def test_register_tokens_absent_from_prompt_blocks():
+    """Rendered invoke, parallel and preamble text contain no emphatic tokens; the requirements
+    are pinned by the tests above, so the register stays plain without losing them.
+    """
     blocks = [sub_agent_invoke(CMD), parallel_constraint(2)]
     for out in _all_dispatches(None):
         blocks.append(out.split("AGENTS:")[0] if "AGENTS:" in out else out)

```


### Milestone 7: AST dispatch nodes: effort field and plain-register renderer

**Files**: skills/scripts/skills/lib/workflow/ast/dispatch.py, skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py, skills/scripts/tests/test_ast.py

**Requirements**:

- SubagentDispatchNode, TemplateDispatchNode and RosterDispatchNode carry effort: str | None = None after model; construction with an effort outside EFFORT_LEVELS (imported from skills.lib.workflow.constants, never from prompts) raises ValueError in __post_init__ (M13, DL-004)
- render_subagent_dispatch emits <effort>value</effort> after <model>, or <effort>DEFAULT (omit effort parameter from Task tool)</effort> when None (M13)
- _build_model_selection(model, effort) adds an effort line in both branches: 'Set effort: VALUE on each Task call.' or 'Omit the effort parameter (agent default).' (M13)
- _build_execution_constraint renders <execution_constraint type="parallel"> with the one-message sentence naming the count and no MUST/FORBIDDEN (M11)
- Existing construction sites (refactor.py TemplateDispatchNode, module docstring examples) run unchanged
- Runs in wave 2 after M-006 has landed EFFORT_LEVELS in constants.py
- Two commits: M11 (renderer constraint) then M13 (nodes, renderer effort, tests)

**Acceptance Criteria**:

- render_template_dispatch(TemplateDispatchNode(..., model='haiku')) output contains 'type="parallel"', 'Send all 2 Task calls in this one message', 'Use HAIKU for all agents.' and 'Omit the effort parameter (agent default).' and none of 'MANDATORY', 'FORBIDDEN', 'MUST'
- with effort='low' the same render contains 'Set effort: low on each Task call.'; render_subagent_dispatch with effort='medium' contains '<effort>medium</effort>'; SubagentDispatchNode(effort='turbo', ...) raises ValueError
- cd skills/scripts && uvx --with pydantic --with hypothesis pytest tests/test_ast.py tests/ -v passes
- grep -n 'from skills.lib.workflow.prompts' skills/scripts/skills/lib/workflow/ast/dispatch.py returns nothing; grep -c 'from skills.lib.workflow.constants import EFFORT_LEVELS' returns 1

**Tests**:

- unit: tests/test_ast.py (extended with a TestDispatchEffort class), scenarios: normal (effort rendered on all three node types); edge (None renders the explicit omit line in both XML forms); error (ValueError at construction for an unknown level)
- manual (probe P1, group C, DL-010): covered by the M-006 P1 run; the ast renderer output is what the planner's QR waves use, so observe the same first-call and one-message behavior there

#### Code Intent

- **CI-M-007-001** `skills/scripts/skills/lib/workflow/ast/dispatch.py::SubagentDispatchNode`: Field effort: str | None = None after model with the comment listing the five levels; __post_init__ raises ValueError when effort is not None and not in EFFORT_LEVELS, imported at module top from skills.lib.workflow.constants beside the dataclasses import (the ast package imports nothing from prompts). The module docstring's RosterDispatchNode example shows effort="low" beside model="sonnet" (M13). (refs: DL-004)
- **CI-M-007-002** `skills/scripts/skills/lib/workflow/ast/dispatch.py::TemplateDispatchNode`: Same effort field and __post_init__ validation (M13). (refs: DL-004)
- **CI-M-007-003** `skills/scripts/skills/lib/workflow/ast/dispatch.py::RosterDispatchNode`: Same effort field and __post_init__ validation (M13). (refs: DL-004)
- **CI-M-007-004** `skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py::_build_execution_constraint`: Returns '  <execution_constraint type="parallel">', '    Send all {count} Task calls in this one message; none depends on another's result.', '    One message containing Task call 1 through Task call {count}, not one call per message.', '  </execution_constraint>' (M11). (refs: DL-012)
- **CI-M-007-005** `skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py::_build_model_selection`: Signature _build_model_selection(model: str | None, effort: str | None); the None-model branch keeps its two lines with 'Do not carry forward model selections from previous steps.' in sentence case; both branches append 'Set effort: {effort} on each Task call.' when effort is set or 'Omit the effort parameter (agent default).' when None; the docstring explains effort gets the same explicit-default treatment as model (M13). (refs: DL-004)
- **CI-M-007-006** `skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py::render_subagent_dispatch`: After the <model> line emits '<effort>{effort}</effort>' or '<effort>DEFAULT (omit effort parameter from Task tool)</effort>' (M13). (refs: DL-004)
- **CI-M-007-007** `skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py::render_template_dispatch`: Passes node.effort to _build_model_selection (M13). (refs: DL-004)
- **CI-M-007-008** `skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py::render_roster_dispatch`: Passes node.effort to _build_model_selection (M13). (refs: DL-004)
- **CI-M-007-009** `skills/scripts/tests/test_ast.py::TestDispatchEffort`: New test class: effort rendered for each of the three node types, explicit omit lines when None, ValueError at construction for an unknown level, execution_constraint type is parallel and names the count (M11, M13). (refs: DL-004, DL-012)

#### Code Changes

**CC-M-007-001** (skills/scripts/skills/lib/workflow/ast/dispatch.py) - implements CI-M-007-001

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch.py
@@ -46,6 +46,7 @@
             ),
             command='python3 -m skills.subagent --step 1',
             model="sonnet",
+            effort="low",
         )
         # Each agent receives shared_context + unique prompt
 
@@ -56,6 +57,8 @@
 """
 
 from dataclasses import dataclass
+
+from skills.lib.workflow.constants import EFFORT_LEVELS
 
 
 @dataclass(frozen=True)
@@ -69,6 +72,11 @@
     command: str                 # invoke command for step 1
     prompt: str = ""             # optional context; empty = no <prompt> element
     model: str | None = None     # "haiku", "sonnet", "opus", "fable"
+    effort: str | None = None    # "low", "medium", "high", "xhigh", "max"
+
+    def __post_init__(self):
+        if self.effort is not None and self.effort not in EFFORT_LEVELS:
+            raise ValueError(f"effort must be one of {', '.join(EFFORT_LEVELS)}")
 
 
 @dataclass(frozen=True)

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch.py
@@ -58,6 +58,8 @@
 
 from dataclasses import dataclass
 
+# Imported from the lib constants module, not from the plain-text prompts package, so the typed AST layer
+# does not depend on its sibling.
 from skills.lib.workflow.constants import EFFORT_LEVELS
 
 
@@ -75,6 +77,11 @@
     effort: str | None = None    # "low", "medium", "high", "xhigh", "max"
 
     def __post_init__(self):
+        """Reject an effort outside EFFORT_LEVELS.
+
+        Validation runs at construction so a bad node fails where it is built, not when the
+        dispatch renders. None is valid and means the agent's frontmatter effort applies.
+        """
         if self.effort is not None and self.effort not in EFFORT_LEVELS:
             raise ValueError(f"effort must be one of {', '.join(EFFORT_LEVELS)}")
 

```


**CC-M-007-002** (skills/scripts/skills/lib/workflow/ast/dispatch.py) - implements CI-M-007-002

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch.py
@@ -95,7 +95,12 @@
     targets: tuple[dict[str, str], ...]  # variable bindings per target (tuple for frozen)
     command: str                       # command with $var placeholders
     model: str | None = None
+    effort: str | None = None          # "low", "medium", "high", "xhigh", "max"
     instruction: str | None = None     # optional instruction text
+
+    def __post_init__(self):
+        if self.effort is not None and self.effort not in EFFORT_LEVELS:
+            raise ValueError(f"effort must be one of {', '.join(EFFORT_LEVELS)}")
 
 
 @dataclass(frozen=True)

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch.py
@@ -99,6 +99,11 @@
     instruction: str | None = None     # optional instruction text
 
     def __post_init__(self):
+        """Reject an effort outside EFFORT_LEVELS.
+
+        Validation runs at construction so a bad node fails where it is built, not when the
+        dispatch renders. None is valid and means the agent's frontmatter effort applies.
+        """
         if self.effort is not None and self.effort not in EFFORT_LEVELS:
             raise ValueError(f"effort must be one of {', '.join(EFFORT_LEVELS)}")
 

```


**CC-M-007-003** (skills/scripts/skills/lib/workflow/ast/dispatch.py) - implements CI-M-007-003

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch.py
@@ -119,7 +119,12 @@
     agents: tuple[str, ...]            # unique prompt per agent (tuple for frozen)
     command: str                       # fixed: same for all agents
     model: str | None = None
+    effort: str | None = None          # "low", "medium", "high", "xhigh", "max"
     instruction: str | None = None     # optional instruction text
+
+    def __post_init__(self):
+        if self.effort is not None and self.effort not in EFFORT_LEVELS:
+            raise ValueError(f"effort must be one of {', '.join(EFFORT_LEVELS)}")
 
 
 __all__ = [

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch.py
@@ -123,6 +123,11 @@
     instruction: str | None = None     # optional instruction text
 
     def __post_init__(self):
+        """Reject an effort outside EFFORT_LEVELS.
+
+        Validation runs at construction so a bad node fails where it is built, not when the
+        dispatch renders. None is valid and means the agent's frontmatter effort applies.
+        """
         if self.effort is not None and self.effort not in EFFORT_LEVELS:
             raise ValueError(f"effort must be one of {', '.join(EFFORT_LEVELS)}")
 

```


**CC-M-007-004** (skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py) - implements CI-M-007-004

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
@@ -58,21 +58,11 @@
 
 
 def _build_execution_constraint(count: int) -> str:
-    """Build MANDATORY_PARALLEL execution constraint XML."""
+    """Build parallel execution constraint XML."""
     lines = [
-        '  <execution_constraint type="MANDATORY_PARALLEL">',
-        f"    You MUST dispatch ALL {count} agents in ONE assistant message.",
-        "    Your message must contain exactly N Task tool calls, issued together.",
-        "",
-        "    CORRECT (single message, multiple tools):",
-        "      [You send ONE message containing Task call 1, Task call 2, ... Task call N]",
-        "",
-        "    WRONG (sequential):",
-        "      [You send message with Task call 1]",
-        "      [You wait for result]",
-        "      [You send message with Task call 2]",
-        "",
-        "    FORBIDDEN: Waiting for any agent before dispatching the next.",
+        '  <execution_constraint type="parallel">',
+        f"    Send all {count} Task calls in this one message; none depends on another's result.",
+        f"    One message containing Task call 1 through Task call {count}, not one call per message.",
         "  </execution_constraint>",
     ]
     return "\n".join(lines)

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
@@ -58,7 +58,12 @@
 
 
 def _build_execution_constraint(count: int) -> str:
-    """Build parallel execution constraint XML."""
+    """Build parallel execution constraint XML.
+
+    The type attribute is read by the model as part of the register, so it is "parallel", and the body
+    states the batching requirement with its reason (the calls are independent). refactor.py writes the
+    same block by hand, so the two change together.
+    """
     lines = [
         '  <execution_constraint type="parallel">',
         f"    Send all {count} Task calls in this one message; none depends on another's result.",

```


**CC-M-007-005** (skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py) - implements CI-M-007-005

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
@@ -68,8 +68,8 @@
     return "\n".join(lines)
 
 
-def _build_model_selection(model: str | None) -> str:
-    """Build model selection guidance XML.
+def _build_model_selection(model: str | None, effort: str | None) -> str:
+    """Build model and effort selection guidance XML.
 
     Always emits explicit guidance, even when model is None. This prevents
     LLM pattern-matching errors where model selection from a previous step
@@ -78,21 +78,21 @@
 
     Silent omission (returning "") leaves the LLM to infer from prior context.
     Explicit "use default" provides a counter-signal that breaks the
-    pattern-matching chain.
+    pattern-matching chain. Effort gets the same explicit-default treatment
+    as model, for the same reason.
     """
     if model is None:
-        lines = [
-            "  <model_selection>",
+        body = [
             "    Use DEFAULT model (omit model parameter from Task tool).",
-            "    Do NOT carry forward model selections from previous steps.",
-            "  </model_selection>",
+            "    Do not carry forward model selections from previous steps.",
         ]
-        return "\n".join(lines)
-    lines = [
-        "  <model_selection>",
-        f"    Use {model.upper()} for all agents.",
-        "  </model_selection>",
-    ]
+    else:
+        body = [f"    Use {model.upper()} for all agents."]
+    if effort is None:
+        body.append("    Omit the effort parameter (agent default).")
+    else:
+        body.append(f"    Set effort: {effort} on each Task call.")
+    lines = ["  <model_selection>", *body, "  </model_selection>"]
     return "\n".join(lines)
 
 

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
@@ -80,6 +80,8 @@
     Explicit "use default" provides a counter-signal that breaks the
     pattern-matching chain. Effort gets the same explicit-default treatment
     as model, for the same reason.
+
+    Model and effort share one block so the orchestrator reads both Task parameters together.
     """
     if model is None:
         body = [

```


**CC-M-007-006** (skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py) - implements CI-M-007-006

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
@@ -125,6 +125,11 @@
     else:
         lines.append('  <model>DEFAULT (omit model parameter from Task tool)</model>')
 
+    if node.effort:
+        lines.append(f'  <effort>{node.effort}</effort>')
+    else:
+        lines.append('  <effort>DEFAULT (omit effort parameter from Task tool)</effort>')
+
     if node.prompt:
         lines.append("  <prompt>")
         for line in node.prompt.split("\n"):

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
@@ -125,6 +125,8 @@
     else:
         lines.append('  <model>DEFAULT (omit model parameter from Task tool)</model>')
 
+    # Same explicit-default treatment as model: a missing effort renders as DEFAULT so a value from an
+    # earlier step is not reused.
     if node.effort:
         lines.append(f'  <effort>{node.effort}</effort>')
     else:

```


**CC-M-007-007** (skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py) - implements CI-M-007-007

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
@@ -180,7 +180,7 @@
 
     lines.append(_build_execution_constraint(count))
     lines.append("")
-    lines.append(_build_model_selection(node.model))
+    lines.append(_build_model_selection(node.model, node.effort))
     lines.append("")
 
     lines.append("  <agents>")

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
@@ -180,6 +180,7 @@
 
     lines.append(_build_execution_constraint(count))
     lines.append("")
+    # Template dispatch: one model/effort block covers every agent entry.
     lines.append(_build_model_selection(node.model, node.effort))
     lines.append("")
 

```


**CC-M-007-008** (skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py) - implements CI-M-007-008

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
@@ -235,7 +235,7 @@
 
     lines.append(_build_execution_constraint(count))
     lines.append("")
-    lines.append(_build_model_selection(node.model))
+    lines.append(_build_model_selection(node.model, node.effort))
     lines.append("")
 
     if node.shared_context:

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
+++ b/skills/scripts/skills/lib/workflow/ast/dispatch_renderer.py
@@ -235,6 +235,7 @@
 
     lines.append(_build_execution_constraint(count))
     lines.append("")
+    # Roster dispatch: one model/effort block covers every agent entry.
     lines.append(_build_model_selection(node.model, node.effort))
     lines.append("")
 

```


**CC-M-007-009** (skills/scripts/tests/test_ast.py) - implements CI-M-007-009

**Code:**

```diff
--- a/skills/scripts/tests/test_ast.py
+++ b/skills/scripts/tests/test_ast.py
@@ -238,5 +238,55 @@
         assert "</outer>" in result
 
 
+class TestDispatchEffort:
+    """Effort field on the three dispatch nodes and its rendering."""
+
+    def _nodes(self, effort):
+        return [
+            SubagentDispatchNode(agent_type="general-purpose", command="python3 -m x --step 1", effort=effort),
+            TemplateDispatchNode(
+                agent_type="general-purpose",
+                template="Explore $name",
+                targets=({"name": "a"}, {"name": "b"}),
+                command="python3 -m x --name $name",
+                effort=effort,
+            ),
+            RosterDispatchNode(
+                agent_type="general-purpose",
+                shared_context="ctx",
+                agents=("one", "two"),
+                command="python3 -m x --step 1",
+                effort=effort,
+            ),
+        ]
+
+    def test_effort_rendered_for_each_node_type(self):
+        sub, tpl, ros = self._nodes("low")
+        assert "<effort>low</effort>" in render_subagent_dispatch(sub)
+        assert "Set effort: low on each Task call." in render_template_dispatch(tpl)
+        assert "Set effort: low on each Task call." in render_roster_dispatch(ros)
+
+    def test_unset_effort_renders_explicit_omit_line(self):
+        sub, tpl, ros = self._nodes(None)
+        assert "<effort>DEFAULT (omit effort parameter from Task tool)</effort>" in render_subagent_dispatch(sub)
+        assert "Omit the effort parameter (agent default)." in render_template_dispatch(tpl)
+        assert "Omit the effort parameter (agent default)." in render_roster_dispatch(ros)
+
+    def test_unknown_effort_raises_at_construction(self):
+        for effort in ("turbo", "HIGH", ""):
+            with pytest.raises(ValueError, match="effort must be one of"):
+                self._nodes(effort)
+
+    @pytest.mark.parametrize("effort", EFFORT_LEVELS)
+    def test_every_level_is_accepted(self, effort):
+        assert len(self._nodes(effort)) == 3
+
+    def test_parallel_constraint_type_and_count(self):
+        _, tpl, ros = self._nodes(None)
+        for out in (render_template_dispatch(tpl), render_roster_dispatch(ros)):
+            assert '<execution_constraint type="parallel">' in out
+            assert "Send all 2 Task calls in this one message" in out
+
+
 if __name__ == "__main__":
     pytest.main([__file__, "-v"])

```

**Documentation:**

```diff
--- a/skills/scripts/tests/test_ast.py
+++ b/skills/scripts/tests/test_ast.py
@@ -250,9 +250,17 @@
 
 
 class TestDispatchEffort:
-    """Effort field on the three dispatch nodes and its rendering."""
+    """Effort field on the three dispatch nodes and its rendering.
+
+    The effort lever exists only if scripts can set it per dispatch, so every node type must
+    carry, validate and render it the same way.
+    """
 
     def _nodes(self, effort):
+        """One node of each dispatch type built with the same effort.
+
+        Construction runs __post_init__, so an invalid effort raises here.
+        """
         return [
             SubagentDispatchNode(agent_type="general-purpose", command="python3 -m x --step 1", effort=effort),
             TemplateDispatchNode(
@@ -272,27 +280,32 @@
         ]
 
     def test_effort_rendered_for_each_node_type(self):
+        """A set effort reaches the rendered text of every node type."""
         sub, tpl, ros = self._nodes("low")
         assert "<effort>low</effort>" in render_subagent_dispatch(sub)
         assert "Set effort: low on each Task call." in render_template_dispatch(tpl)
         assert "Set effort: low on each Task call." in render_roster_dispatch(ros)
 
     def test_unset_effort_renders_explicit_omit_line(self):
+        """An unset effort renders an explicit omit line, so no value carries over from a previous step."""
         sub, tpl, ros = self._nodes(None)
         assert "<effort>DEFAULT (omit effort parameter from Task tool)</effort>" in render_subagent_dispatch(sub)
         assert "Omit the effort parameter (agent default)." in render_template_dispatch(tpl)
         assert "Omit the effort parameter (agent default)." in render_roster_dispatch(ros)
 
     def test_unknown_effort_raises_at_construction(self):
+        """Values outside EFFORT_LEVELS, including wrong case and the empty string, fail when the node is built."""
         for effort in ("turbo", "HIGH", ""):
             with pytest.raises(ValueError, match="effort must be one of"):
                 self._nodes(effort)
 
     @pytest.mark.parametrize("effort", EFFORT_LEVELS)
     def test_every_level_is_accepted(self, effort):
+        """The accepted set equals EFFORT_LEVELS, so a level added there is covered without editing this test."""
         assert len(self._nodes(effort)) == 3
 
     def test_parallel_constraint_type_and_count(self):
+        """The parallel constraint uses type=parallel and states the dispatch count in its one-message sentence."""
         _, tpl, ros = self._nodes(None)
         for out in (render_template_dispatch(tpl), render_roster_dispatch(ros)):
             assert '<execution_constraint type="parallel">' in out

```


**CC-M-007-010** (skills/scripts/tests/test_ast.py) - implements CI-M-007-009

**Code:**

```diff
--- a/skills/scripts/tests/test_ast.py
+++ b/skills/scripts/tests/test_ast.py
@@ -23,6 +23,17 @@
     render,
     W,
 )
+from skills.lib.workflow.constants import EFFORT_LEVELS
+from skills.lib.workflow.ast.dispatch import (
+    SubagentDispatchNode,
+    TemplateDispatchNode,
+    RosterDispatchNode,
+)
+from skills.lib.workflow.ast.dispatch_renderer import (
+    render_subagent_dispatch,
+    render_template_dispatch,
+    render_roster_dispatch,
+)
 
 
 # Strategy builders for generative testing

```

**Documentation:**

```diff
--- a/skills/scripts/tests/test_ast.py
+++ b/skills/scripts/tests/test_ast.py
@@ -23,6 +23,7 @@
     render,
     W,
 )
+# EFFORT_LEVELS parametrizes the acceptance test so the test follows the tuple.
 from skills.lib.workflow.constants import EFFORT_LEVELS
 from skills.lib.workflow.ast.dispatch import (
     SubagentDispatchNode,

```


### Milestone 8: Skill scripts: deepthink, refactor, incoherence, plan_code_execute

**Files**: skills/scripts/skills/deepthink/think.py, skills/scripts/skills/refactor/refactor.py, skills/scripts/skills/refactor/explore.py, skills/scripts/skills/incoherence/incoherence.py, skills/scripts/skills/planner/developer/plan_code_execute.py

**Requirements**:

- think.py ABSTRACTION_INSTRUCTIONS, SYNTHESIS_FULL_INSTRUCTIONS and SYNTHESIS_QUICK_INSTRUCTIONS carry no 'Work through this thoroughly. Avoid shortcuts. Show reasoning step by step.' line; REFINEMENT_INSTRUCTIONS reads 'Avoid quick "looks good" assessments.' (H3)
- refactor.py's two xml_format_mandate blocks and incoherence.py's one state the XML contract with its reason and no CRITICAL/MUST/DO NOT (M11)
- refactor.py format_step_4's hand-rolled execution_constraint matches the renderer's register: type parallel, one-message sentence with N, and the subagent_type rule as a plain sentence (M11)
- explore.py step 5 output format carries no token numbers; the WHY comment explains the 8-finding cap and the evidence minimum (M8)
- plan_code_execute.py's return-format lines carry no token number (M8)
- Commits: H3 (think.py), M11 (refactor.py mandates), M11 (refactor.py step 4 block), M11 (incoherence.py), M8 (explore.py), M8 (plan_code_execute.py)

**Acceptance Criteria**:

- grep -n 'Show reasoning step by step\|Avoid shortcuts' skills/scripts/skills/deepthink/think.py returns nothing; grep -c "Avoid quick 'looks good' assessments" returns 1
- grep -n 'CRITICAL\|MANDATORY_PARALLEL\|FORBIDDEN\|DO NOT interpret' skills/scripts/skills/refactor/refactor.py skills/scripts/skills/incoherence/incoherence.py returns nothing
- grep -n 'TOKEN BUDGET\|MAX 1200\|MAX 200 tokens' skills/scripts/skills/refactor/explore.py skills/scripts/skills/planner/developer/plan_code_execute.py returns nothing; explore.py step 5 output contains 'At most 8 findings'
- python3 -m skills.refactor.refactor --step 4 --n 10 (and every other step of the five scripts via test_workflow_steps.py) exits 0
- cd skills/scripts && uvx --with pydantic --with hypothesis pytest tests/ -v passes

**Tests**:

- structural: existing tests/test_workflow_steps.py enumerates every step of deepthink, refactor, incoherence and the planner and fails on a syntax or format error; manual: one deepthink run on a small question confirms the synthesis steps still produce PART A-C output without a reasoning-extraction refusal
- manual (probe P3, group C, DL-010): one deepthink run on the fixed question; observe PART A-C output from the synthesis step and no reasoning-extraction refusal; re-add on regression: nothing (the deleted line is the documented cause); manual (probe P1, group C): return sizes of explore and plan_code_execute turns against the Baseline; re-add on regression: R-002 one total ceiling sentence

#### Code Intent

- **CI-M-008-001** `skills/scripts/skills/deepthink/think.py::ABSTRACTION_INSTRUCTIONS`: The second line ('Work through this thoroughly. Avoid shortcuts. Show reasoning step by step.') is removed; PART A follows the first line after the blank (H3). (refs: DL-017)
- **CI-M-008-002** `skills/scripts/skills/deepthink/think.py::SYNTHESIS_FULL_INSTRUCTIONS`: The 'Work through thoroughly. Avoid shortcuts. Show reasoning step by step.' line is removed (H3). (refs: DL-017)
- **CI-M-008-003** `skills/scripts/skills/deepthink/think.py::SYNTHESIS_QUICK_INSTRUCTIONS`: The same line is removed (H3). (refs: DL-017)
- **CI-M-008-004** `skills/scripts/skills/deepthink/think.py::REFINEMENT_INSTRUCTIONS`: The line reads "Avoid quick 'looks good' assessments." with no 'Work through thoroughly' prefix (H3). (refs: DL-017)
- **CI-M-008-005** `skills/scripts/skills/refactor/refactor.py::format_step_1`: xml_mandate_text reads: '<xml_format_mandate>' / 'Script outputs use XML. Execute the action in <current_action>, then invoke the exact command in <invoke_after>; the <next> block restates it. For a branching <invoke_after>, <if_custom> applies when mode is CUSTOM and <if_not_custom> when mode is design, code or both. Commands are copied unchanged and no step is skipped: the script carries the workflow state, so a modified command loses it.' / '</xml_format_mandate>' (M11). (refs: DL-006)
- **CI-M-008-006** `skills/scripts/skills/refactor/refactor.py::format_step_2`: xml_mandate_text reads the same without the branching sentence (M11). (refs: DL-006)
- **CI-M-008-007** `skills/scripts/skills/refactor/refactor.py::format_step_4`: The execution_constraint lines read: '  <execution_constraint type="parallel">', '    Send all N Task calls in this one message; none depends on another's result.', '    Use subagent_type "general-purpose", not "Explore".', '  </execution_constraint>' (M11). (refs: DL-012)
- **CI-M-008-008** `skills/scripts/skills/refactor/explore.py::format_step_5`: The TOKEN BUDGET block is replaced by: 'RETURN FORMAT:', '  - At most 8 findings; if more, keep the highest severity, cross-file evidence first', '  - Each finding carries a verifiable code snippet (3-5 lines), an impact statement and an occurrence count', '  - Drop low-relevance findings before shortening high-relevance ones'. The preceding WHY comment explains the 8-finding cap (prioritization at the source, where search context exists) and the evidence minimum (snippet, impact, occurrences make a finding verifiable downstream) without token counts or references to earlier budgets (M8). (refs: DL-005)
- **CI-M-008-009** `skills/scripts/skills/planner/developer/plan_code_execute.py::get_step_guidance`: The header line reads 'OUTPUT FORMAT (the orchestrator reads plan.json directly):' and the two lines after it read 'Return status lines only; plan.json carries the content.' and 'Do not include diff content in the return; plan.json has the changes.' (M8). (refs: DL-005, DL-015)
- **CI-M-008-010** `skills/scripts/skills/incoherence/incoherence.py::format_output`: The step-1 xml_format_mandate reads: '<xml_format_mandate>' / 'Script outputs use XML. Execute the action in <current_action>, then invoke the exact command in <invoke_after>. Commands are copied unchanged and no step is skipped: the script carries the workflow state.' / '</xml_format_mandate>' (M11). (refs: DL-006)

#### Code Changes

**CC-M-008-001** (skills/scripts/skills/deepthink/think.py) - implements CI-M-008-001

**Code:**

```diff
--- a/skills/scripts/skills/deepthink/think.py
+++ b/skills/scripts/skills/deepthink/think.py
@@ -110,7 +110,6 @@
 
 ABSTRACTION_INSTRUCTIONS = (
     "Before diving into specifics, step back and identify high-level context.\n"
-    "Work through this thoroughly. Avoid shortcuts. Show reasoning step by step.\n"
     "\n"
     "PART A - DOMAIN:\n"
     "  What field or domain does this question primarily belong to?\n"

```

**Documentation:**

```diff
--- a/skills/scripts/skills/deepthink/think.py
+++ b/skills/scripts/skills/deepthink/think.py
@@ -108,6 +108,8 @@
 
 # --- STEP 2: ABSTRACTION ----------------------------------------------------
 
+# The step output defines what is returned. No 'show reasoning step by step' line: a request to write
+# out reasoning can be refused as reasoning extraction on current models, and depth comes from effort.
 ABSTRACTION_INSTRUCTIONS = (
     "Before diving into specifics, step back and identify high-level context.\n"
     "\n"

```


**CC-M-008-002** (skills/scripts/skills/deepthink/think.py) - implements CI-M-008-002

**Code:**

```diff
--- a/skills/scripts/skills/deepthink/think.py
+++ b/skills/scripts/skills/deepthink/think.py
@@ -647,7 +647,6 @@
 SYNTHESIS_FULL_INSTRUCTIONS = (
     "Integrate aggregated findings into a coherent response.\n"
     "Hint: Prioritize aspects matching the EVALUATION CRITERIA from Step 3.\n"
-    "Work through thoroughly. Avoid shortcuts. Show reasoning step by step.\n"
     "\n"
     "SYNTHESIS GUIDELINES:\n"
     "  1. Use evaluation criteria from Step 3 to guide integration\n"

```

**Documentation:**

```diff
--- a/skills/scripts/skills/deepthink/think.py
+++ b/skills/scripts/skills/deepthink/think.py
@@ -644,6 +644,7 @@
 
 # --- STEP 12: INITIAL_SYNTHESIS ---------------------------------------------
 
+# The synthesis guidelines define the output; no request to show reasoning (see ABSTRACTION_INSTRUCTIONS).
 SYNTHESIS_FULL_INSTRUCTIONS = (
     "Integrate aggregated findings into a coherent response.\n"
     "Hint: Prioritize aspects matching the EVALUATION CRITERIA from Step 3.\n"

```


**CC-M-008-003** (skills/scripts/skills/deepthink/think.py) - implements CI-M-008-003

**Code:**

```diff
--- a/skills/scripts/skills/deepthink/think.py
+++ b/skills/scripts/skills/deepthink/think.py
@@ -711,7 +711,6 @@
 SYNTHESIS_QUICK_INSTRUCTIONS = (
     "Based on abstraction (Step 2) and analogies (Step 4), synthesize response.\n"
     "Hint: Prioritize aspects matching the EVALUATION CRITERIA from Step 3.\n"
-    "Work through thoroughly. Avoid shortcuts. Show reasoning step by step.\n"
     "\n"
     "PART A - CORE ANSWER:\n"
     "  What is your response to the original question?\n"

```

**Documentation:**

```diff
--- a/skills/scripts/skills/deepthink/think.py
+++ b/skills/scripts/skills/deepthink/think.py
@@ -708,6 +708,7 @@
     "This synthesis will be evaluated in Step 13. Expect to refine it."
 )
 
+# PART A-C define the output; no request to show reasoning (see ABSTRACTION_INSTRUCTIONS).
 SYNTHESIS_QUICK_INSTRUCTIONS = (
     "Based on abstraction (Step 2) and analogies (Step 4), synthesize response.\n"
     "Hint: Prioritize aspects matching the EVALUATION CRITERIA from Step 3.\n"

```


**CC-M-008-004** (skills/scripts/skills/deepthink/think.py) - implements CI-M-008-004

**Code:**

```diff
--- a/skills/scripts/skills/deepthink/think.py
+++ b/skills/scripts/skills/deepthink/think.py
@@ -757,7 +757,7 @@
     "to step 14 unless confidence is CERTAIN or this is iteration 5.\n"
     "\n"
     "Critically evaluate the current synthesis.\n"
-    "Work through thoroughly -- avoid quick 'looks good' assessments.\n"
+    "Avoid quick 'looks good' assessments.\n"
     "\n"
     "PART A - VERIFICATION QUESTION GENERATION:\n"
     "  Generate 3-5 verification questions that would test correctness.\n"

```

**Documentation:**

```diff
--- a/skills/scripts/skills/deepthink/think.py
+++ b/skills/scripts/skills/deepthink/think.py
@@ -750,6 +750,8 @@
 
 # --- STEP 13: ITERATIVE_REFINEMENT ------------------------------------------
 
+# Keeps the quality bar (no quick 'looks good' verdicts) as a plain statement; the request to show
+# reasoning is omitted for the reason given at ABSTRACTION_INSTRUCTIONS.
 REFINEMENT_INSTRUCTIONS = (
     "ITERATION {iteration} OF {max_iter}\n"
     "\n"

```


**CC-M-008-005** (skills/scripts/skills/refactor/refactor.py) - implements CI-M-008-005

**Code:**

```diff
--- a/skills/scripts/skills/refactor/refactor.py
+++ b/skills/scripts/skills/refactor/refactor.py
@@ -1060,16 +1060,7 @@
     parts.append("")
 
     xml_mandate_text = """<xml_format_mandate>
-CRITICAL: All script outputs use XML format. You MUST:
-
-1. Execute the action in <current_action>
-2. When complete, invoke the exact command in <invoke_after>
-3. The <next> block re-states the command -- execute it
-4. For branching <invoke_after>, choose based on outcome:
-   - <if_custom>: Use when mode is CUSTOM
-   - <if_not_custom>: Use when mode is design/code/both
-
-DO NOT modify commands. DO NOT skip steps. DO NOT interpret.
+Script outputs use XML. Execute the action in <current_action>, then invoke the exact command in <invoke_after>; the <next> block restates it. For a branching <invoke_after>, <if_custom> applies when mode is CUSTOM and <if_not_custom> when mode is design, code or both. Commands are copied unchanged and no step is skipped: the script carries the workflow state, so a modified command loses it.
 </xml_format_mandate>"""
     parts.append(xml_mandate_text)
     parts.append("")

```

**Documentation:**

```diff
--- a/skills/scripts/skills/refactor/refactor.py
+++ b/skills/scripts/skills/refactor/refactor.py
@@ -1059,6 +1059,8 @@
     parts.append(render_step_header(StepHeaderNode(title=info["title"], script="refactor", step=1)))
     parts.append("")
 
+    # Bridge text: the script carries workflow state, so commands are copied unchanged and steps are not
+    # skipped. The reason replaces capitalised commands; the requirements are the same.
     xml_mandate_text = """<xml_format_mandate>
 Script outputs use XML. Execute the action in <current_action>, then invoke the exact command in <invoke_after>; the <next> block restates it. For a branching <invoke_after>, <if_custom> applies when mode is CUSTOM and <if_not_custom> when mode is design, code or both. Commands are copied unchanged and no step is skipped: the script carries the workflow state, so a modified command loses it.
 </xml_format_mandate>"""

```


**CC-M-008-006** (skills/scripts/skills/refactor/refactor.py) - implements CI-M-008-006

**Code:**

```diff
--- a/skills/scripts/skills/refactor/refactor.py
+++ b/skills/scripts/skills/refactor/refactor.py
@@ -1158,12 +1158,7 @@
     parts.append("")
 
     xml_mandate_text = """<xml_format_mandate>
-CRITICAL: All script outputs use XML format. You MUST:
-
-1. Execute the action in <current_action>
-2. When complete, invoke the exact command in <invoke_after>
-
-DO NOT modify commands. DO NOT skip steps. DO NOT interpret.
+Script outputs use XML. Execute the action in <current_action>, then invoke the exact command in <invoke_after>. Commands are copied unchanged and no step is skipped: the script carries the workflow state, so a modified command loses it.
 </xml_format_mandate>"""
     parts.append(xml_mandate_text)
     parts.append("")

```

**Documentation:**

```diff
--- a/skills/scripts/skills/refactor/refactor.py
+++ b/skills/scripts/skills/refactor/refactor.py
@@ -1157,6 +1157,8 @@
     parts.append(render_step_header(StepHeaderNode(title=info["title"], script="refactor", step=2)))
     parts.append("")
 
+    # Bridge text: the script carries workflow state, so commands are copied unchanged and steps are not
+    # skipped. The reason replaces capitalised commands; the requirements are the same.
     xml_mandate_text = """<xml_format_mandate>
 Script outputs use XML. Execute the action in <current_action>, then invoke the exact command in <invoke_after>. Commands are copied unchanged and no step is skipped: the script carries the workflow state, so a modified command loses it.
 </xml_format_mandate>"""

```


**CC-M-008-007** (skills/scripts/skills/refactor/refactor.py) - implements CI-M-008-007

**Code:**

```diff
--- a/skills/scripts/skills/refactor/refactor.py
+++ b/skills/scripts/skills/refactor/refactor.py
@@ -1349,10 +1349,9 @@
         "    Launch one general-purpose sub-agent per verified category.",
         "  </instruction>",
         "",
-        '  <execution_constraint type="MANDATORY_PARALLEL">',
-        "    You MUST dispatch ALL agents in ONE assistant message.",
-        "    FORBIDDEN: Waiting for any agent before dispatching the next.",
-        '    FORBIDDEN: Using "Explore" subagent_type. Use "general-purpose".',
+        '  <execution_constraint type="parallel">',
+        "    Send all N Task calls in this one message; none depends on another's result.",
+        '    Use subagent_type "general-purpose", not "Explore".',
         "  </execution_constraint>",
         "",
         "  <model_selection>",

```

**Documentation:**

```diff
--- a/skills/scripts/skills/refactor/refactor.py
+++ b/skills/scripts/skills/refactor/refactor.py
@@ -1349,6 +1349,8 @@
         "    Launch one general-purpose sub-agent per verified category.",
         "  </instruction>",
         "",
+        # Hand-written copy of dispatch_renderer's execution_constraint; both use type=parallel and the same
+        # sentence so the library and this script give one signal.
         '  <execution_constraint type="parallel">',
         "    Send all N Task calls in this one message; none depends on another's result.",
         '    Use subagent_type "general-purpose", not "Explore".',

```


**CC-M-008-008** (skills/scripts/skills/refactor/explore.py) - implements CI-M-008-008

**Code:**

```diff
--- a/skills/scripts/skills/refactor/explore.py
+++ b/skills/scripts/skills/refactor/explore.py
@@ -378,25 +378,7 @@
         "",
         "OUTPUT FORMAT (strict):",
         "",
-        # WHY token budget increased from 50 to 100 tokens per finding:
-        #
-        # Minimum viable evidence requires:
-        #   - Code snippet (2-5 lines): 45-75 tokens with indentation
-        #   - Impact statement: 25-40 tokens for "Blocks X because Y"
-        #   - Occurrences metadata: 15-25 tokens (count + verification)
-        #   Total: 85-140 tokens for complete evidence
-        #
-        # At 50 tokens, agents were forced to choose between:
-        #   - Code OR impact (incomplete evidence)
-        #   - Truncated code (not compilable/verifiable)
-        #   - Generic impact (not specific to this codebase)
-        #
-        # 100 tokens is the minimum that fits all 4 evidence components without truncation.
-        #
-        # WHY max 8 findings instead of unlimited with 50-token budget:
-        #
-        # Previous model: 500 tokens / 50 per finding = 10 findings (but all truncated)
-        # New model: 1200 tokens / 100 per finding = 12 findings (but capped at 8)
+        # WHY max 8 findings:
         #
         # The 8-finding cap forces prioritization BEFORE writing:
         #   - Agents must rank by severity, not report exhaustively
@@ -406,14 +388,17 @@
         # This is better than post-hoc filtering because:
         #   - Agents have full search context (Cluster step does not)
         #   - Severity judgment happens closest to the code
-        #   - Token budget concentrates on high-value findings
-        "TOKEN BUDGET (ENFORCED):",
-        "  - Total return: MAX 1200 tokens",
-        "  - Finding count limit: MAX 8 findings",
-        "  - Per finding: MIN 100 tokens (evidence must be verifiable)",
-        "  - Budget breakdown: 75 tokens code (5 lines) + 40 impact + 25 occurrence = 140 typical",
-        "  - If > 8 findings, keep highest severity with cross-file evidence priority",
-        "  - If budget pressure, prefer 3-line code snippets over dropping findings",
+        #
+        # WHY every finding carries a snippet, an impact statement and an
+        # occurrence count:
+        #
+        # A finding is verifiable downstream only with all three. The snippet
+        # shows the code is real, the impact states what it blocks, degrades
+        # or risks, and the occurrence count shows how widespread it is.
+        "RETURN FORMAT:",
+        "  - At most 8 findings; if more, keep the highest severity, cross-file evidence first",
+        "  - Each finding carries a verifiable code snippet (3-5 lines), an impact statement and an occurrence count",
+        "  - Drop low-relevance findings before shortening high-relevance ones",
         "",
         # WHY impact tag requires "Blocks/Degrades/Risks" structure:
         #

```

**Documentation:**

```diff
--- a/skills/scripts/skills/refactor/explore.py
+++ b/skills/scripts/skills/refactor/explore.py
@@ -395,6 +395,12 @@
         # A finding is verifiable downstream only with all three. The snippet
         # shows the code is real, the impact states what it blocks, degrades
         # or risks, and the occurrence count shows how widespread it is.
+        #
+        # WHY the return carries no token budget:
+        #
+        # A numeric cap per finding starves the evidence that makes a finding verifiable. The
+        # orchestrator-context concern is met by the mechanism instead: the finding-count cap and the drop
+        # order bound the return, and low-relevance findings go first.
         "RETURN FORMAT:",
         "  - At most 8 findings; if more, keep the highest severity, cross-file evidence first",
         "  - Each finding carries a verifiable code snippet (3-5 lines), an impact statement and an occurrence count",

```


**CC-M-008-009** (skills/scripts/skills/planner/developer/plan_code_execute.py) - implements CI-M-008-009

**Code:**

```diff
--- a/skills/scripts/skills/planner/developer/plan_code_execute.py
+++ b/skills/scripts/skills/planner/developer/plan_code_execute.py
@@ -207,10 +207,10 @@
                 "",
                 "---",
                 "",
-                "OUTPUT FORMAT (MINIMAL - orchestrator reads plan.json directly):",
-                "",
-                "TOKEN BUDGET: MAX 200 tokens for return message.",
-                "DO NOT include diff content in return. plan.json has the changes.",
+                "OUTPUT FORMAT (the orchestrator reads plan.json directly):",
+                "",
+                "Return status lines only; plan.json carries the content.",
+                "Do not include diff content in the return; plan.json has the changes.",
                 "",
                 "If all code_changes added successfully:",
                 "  'COMPLETE: Code changes added for [N] intents.'",

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/developer/plan_code_execute.py
+++ b/skills/scripts/skills/planner/developer/plan_code_execute.py
@@ -207,6 +207,10 @@
                 "",
                 "---",
                 "",
+                # WHY status lines only: the orchestrator reads plan.json directly, so repeating content in
+                # the return adds orchestrator context with no reader. The status-only rule bounds the return;
+                # a token number would be a cap met by dropping status detail. The header is plain register
+                # like the rest of the block.
                 "OUTPUT FORMAT (the orchestrator reads plan.json directly):",
                 "",
                 "Return status lines only; plan.json carries the content.",

```


**CC-M-008-010** (skills/scripts/skills/incoherence/incoherence.py) - implements CI-M-008-010

**Code:**

```diff
--- a/skills/scripts/skills/incoherence/incoherence.py
+++ b/skills/scripts/skills/incoherence/incoherence.py
@@ -172,10 +172,7 @@
 
     if step == 1:
         parts.append("""<xml_format_mandate>
-CRITICAL: All script outputs use XML format. You MUST:
-1. Execute the action in <current_action>
-2. When complete, invoke the exact command in <invoke_after>
-3. DO NOT modify commands. DO NOT skip steps.
+Script outputs use XML. Execute the action in <current_action>, then invoke the exact command in <invoke_after>. Commands are copied unchanged and no step is skipped: the script carries the workflow state.
 </xml_format_mandate>""")
         parts.append("")
 

```

**Documentation:**

```diff
--- a/skills/scripts/skills/incoherence/incoherence.py
+++ b/skills/scripts/skills/incoherence/incoherence.py
@@ -171,6 +171,8 @@
     parts.append("")
 
     if step == 1:
+        # Bridge text: the script carries workflow state, so commands are copied unchanged and steps are not
+        # skipped. The reason replaces capitalised commands; the requirements are the same.
         parts.append("""<xml_format_mandate>
 Script outputs use XML. Execute the action in <current_action>, then invoke the exact command in <invoke_after>. Commands are copied unchanged and no step is skipped: the script carries the workflow state.
 </xml_format_mandate>""")

```


### Milestone 9: SKILL.md bodies: one plain sentence

**Files**: skills/codebase-analysis/SKILL.md, skills/decision-critic/SKILL.md, skills/deepthink/SKILL.md, skills/incoherence/SKILL.md, skills/problem-analysis/SKILL.md, skills/prompt-engineer/SKILL.md, skills/refactor/SKILL.md, skills/arxiv-to-md/SKILL.md

**Requirements**:

- Each body's 'When this skill activates, IMMEDIATELY invoke the script. The script IS the workflow.' sentence and each 'Do NOT explore or analyze first. Run the script and follow its output.' line (and the detect/critique variants) are replaced by one sentence: 'Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.' placed where the first of the two stood (M14)
- codebase-analysis keeps its memory-persistence sentence after the new sentence
- Frontmatter description fields are byte-identical; invoke blocks, argument tables and scope sections are unchanged
- One commit (M14) covering the eight files

**Acceptance Criteria**:

- for each of the eight files, git diff shows no change inside the frontmatter block and the body contains exactly one occurrence of 'Run the script first and follow its output'
- grep -n 'IMMEDIATELY\|Do NOT' on the eight bodies (after the closing ---) returns nothing
- cd skills/scripts && uvx --with pydantic --with hypothesis pytest tests/ -v passes

**Tests**:

- structural: tests/test_prompt_register.py (M-003) test_skill_bodies_do_not_shout
- manual (probe P3, group C, DL-010): the deepthink run above starts with the script invocation as the first tool call, no exploration before it; re-add on regression: 'before any exploration' appended to the body sentence

#### Code Intent

- **CI-M-009-001** `skills/codebase-analysis/SKILL.md`: Body paragraph reads: 'Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps. The synthesize step persists findings as Serena memories (mem:core graph) when Serena is configured, which is how a repository's navigation index is bootstrapped.' (M14). (refs: DL-008)
- **CI-M-009-002** `skills/decision-critic/SKILL.md`: The opening sentence pair and the closing 'Do NOT analyze or critique first' line are replaced by the one sentence at the opening position (M14). (refs: DL-008)
- **CI-M-009-003** `skills/deepthink/SKILL.md`: Same replacement (M14). (refs: DL-008)
- **CI-M-009-004** `skills/incoherence/SKILL.md`: Same replacement; Workflow Phases stays (M14). (refs: DL-008)
- **CI-M-009-005** `skills/problem-analysis/SKILL.md`: The 'Do NOT explore or analyze first' line is replaced by the one sentence (M14). (refs: DL-008)
- **CI-M-009-006** `skills/prompt-engineer/SKILL.md`: Same replacement; Scopes stays (M14). (refs: DL-008)
- **CI-M-009-007** `skills/refactor/SKILL.md`: Same replacement; Determining N stays (M14). (refs: DL-008)
- **CI-M-009-008** `skills/arxiv-to-md/SKILL.md`: The 'Do NOT explore or analyze first' line is replaced by the one sentence (M14). (refs: DL-008)

#### Code Changes

**CC-M-009-001** (skills/codebase-analysis/SKILL.md) - implements CI-M-009-001

**Code:**

```diff
--- a/skills/codebase-analysis/SKILL.md
+++ b/skills/codebase-analysis/SKILL.md
@@ -7,7 +7,7 @@
 
 Understanding-focused skill that builds foundational comprehension of codebase structure, patterns, flows, decisions, and context. Serves as foundation for downstream analysis skills (problem-analysis, refactor, etc.).
 
-When this skill activates, IMMEDIATELY invoke the script. The script IS the workflow. The synthesize step persists findings as Serena memories (mem:core graph) when Serena is configured, which is how a repository's navigation index is bootstrapped.
+Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps. The synthesize step persists findings as Serena memories (mem:core graph) when Serena is configured, which is how a repository's navigation index is bootstrapped.
 
 Invoke:
 

```

**Documentation:**

```diff
--- a/skills/codebase-analysis/SKILL.md
+++ b/skills/codebase-analysis/SKILL.md
@@ -9,6 +9,10 @@
 
 Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps. The synthesize step persists findings as Serena memories (mem:core graph) when Serena is configured, which is how a repository's navigation index is bootstrapped.
 
+<!-- The body shapes behavior after the skill has triggered, so it states the rule with its reason at
+normal volume. The frontmatter description is routing text matched against the user request; skills
+under-trigger, so its urgency is deliberate and stays. -->
+
 Invoke:
 
 <invoke working-dir=".claude/skills/scripts" cmd="python3 -m skills.codebase_analysis.analyze --step 1" />

```


**CC-M-009-002** (skills/decision-critic/SKILL.md) - implements CI-M-009-002

**Code:**

```diff
--- a/skills/decision-critic/SKILL.md
+++ b/skills/decision-critic/SKILL.md
@@ -5,8 +5,7 @@
 
 # Decision Critic
 
-When this skill activates, IMMEDIATELY invoke the script. The script IS the
-workflow.
+Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.
 
 ## Invocation
 
@@ -16,5 +15,3 @@
 | --------------- | -------- | --------------------------------------- |
 | `--step`        | Yes      | Current step (1-7)                      |
 | `--decision`    | Step 1   | The decision statement being criticized |
-
-Do NOT analyze or critique first. Run the script and follow its output.

```

**Documentation:**

```diff
--- a/skills/decision-critic/SKILL.md
+++ b/skills/decision-critic/SKILL.md
@@ -7,6 +7,10 @@
 
 Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.
 
+<!-- The body shapes behavior after the skill has triggered, so it states the rule with its reason at
+normal volume. The frontmatter description is routing text matched against the user request; skills
+under-trigger, so its urgency is deliberate and stays. -->
+
 ## Invocation
 
 <invoke working-dir=".claude/skills/scripts" cmd="python3 -m skills.decision_critic.decision_critic --step 1 --decision '<decision text>'" />

```


**CC-M-009-003** (skills/deepthink/SKILL.md) - implements CI-M-009-003

**Code:**

```diff
--- a/skills/deepthink/SKILL.md
+++ b/skills/deepthink/SKILL.md
@@ -5,10 +5,8 @@
 
 # DeepThink
 
-When this skill activates, IMMEDIATELY invoke the script. The script IS the workflow.
+Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.
 
 Invoke:
 
 <invoke working-dir=".claude/skills/scripts" cmd="python3 -m skills.deepthink.think --step 1" />
-
-Do NOT explore or analyze first. Run the script and follow its output.

```

**Documentation:**

```diff
--- a/skills/deepthink/SKILL.md
+++ b/skills/deepthink/SKILL.md
@@ -7,6 +7,10 @@
 
 Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.
 
+<!-- The body shapes behavior after the skill has triggered, so it states the rule with its reason at
+normal volume. The frontmatter description is routing text matched against the user request; skills
+under-trigger, so its urgency is deliberate and stays. -->
+
 Invoke:
 
 <invoke working-dir=".claude/skills/scripts" cmd="python3 -m skills.deepthink.think --step 1" />

```


**CC-M-009-004** (skills/incoherence/SKILL.md) - implements CI-M-009-004

**Code:**

```diff
--- a/skills/incoherence/SKILL.md
+++ b/skills/incoherence/SKILL.md
@@ -5,8 +5,7 @@
 
 # Incoherence Detector
 
-When this skill activates, IMMEDIATELY invoke the script. The script IS the
-workflow.
+Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.
 
 ## Invocation
 
@@ -16,8 +15,6 @@
 | --------------- | -------- | ----------------------------------------- |
 | `--step-number` | Yes      | Current step (starts at 1)                |
 | `--thoughts`    | Yes      | Accumulated state from all previous steps |
-
-Do NOT explore or detect first. Run the script and follow its output.
 
 ## Workflow Phases
 

```

**Documentation:**

```diff
--- a/skills/incoherence/SKILL.md
+++ b/skills/incoherence/SKILL.md
@@ -6,6 +6,10 @@
 # Incoherence Detector
 
 Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.
+
+<!-- The body shapes behavior after the skill has triggered, so it states the rule with its reason at
+normal volume. The frontmatter description is routing text matched against the user request; skills
+under-trigger, so its urgency is deliberate and stays. -->
 
 ## Invocation
 

```


**CC-M-009-005** (skills/problem-analysis/SKILL.md) - implements CI-M-009-005

**Code:**

```diff
--- a/skills/problem-analysis/SKILL.md
+++ b/skills/problem-analysis/SKILL.md
@@ -12,4 +12,4 @@
 
 <invoke working-dir=".claude/skills/scripts" cmd="python3 -m skills.problem_analysis.analyze --step 1" />
 
-Do NOT explore or analyze first. Run the script and follow its output.
+Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.

```

**Documentation:**

```diff
--- a/skills/problem-analysis/SKILL.md
+++ b/skills/problem-analysis/SKILL.md
@@ -13,3 +13,7 @@
 <invoke working-dir=".claude/skills/scripts" cmd="python3 -m skills.problem_analysis.analyze --step 1" />
 
 Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.
+
+<!-- The body shapes behavior after the skill has triggered, so it states the rule with its reason at
+normal volume. The frontmatter description is routing text matched against the user request; skills
+under-trigger, so its urgency is deliberate and stays. -->

```


**CC-M-009-006** (skills/prompt-engineer/SKILL.md) - implements CI-M-009-006

**Code:**

```diff
--- a/skills/prompt-engineer/SKILL.md
+++ b/skills/prompt-engineer/SKILL.md
@@ -5,8 +5,7 @@
 
 # Prompt Engineer
 
-When this skill activates, IMMEDIATELY invoke the script. The script IS the
-workflow.
+Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.
 
 ## Invocation
 
@@ -29,5 +28,3 @@
 - **ecosystem**: Multiple related prompts that interact
 - **greenfield**: No existing prompt, designing from requirements
 - **problem**: Existing prompt(s) with specific issue to fix
-
-Do NOT analyze or explore first. Run the script and follow its output.

```

**Documentation:**

```diff
--- a/skills/prompt-engineer/SKILL.md
+++ b/skills/prompt-engineer/SKILL.md
@@ -6,6 +6,10 @@
 # Prompt Engineer
 
 Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.
+
+<!-- The body shapes behavior after the skill has triggered, so it states the rule with its reason at
+normal volume. The frontmatter description is routing text matched against the user request; skills
+under-trigger, so its urgency is deliberate and stays. -->
 
 ## Invocation
 

```


**CC-M-009-007** (skills/refactor/SKILL.md) - implements CI-M-009-007

**Code:**

```diff
--- a/skills/refactor/SKILL.md
+++ b/skills/refactor/SKILL.md
@@ -5,7 +5,7 @@
 
 # Refactor
 
-When this skill activates, IMMEDIATELY invoke the script. The script IS the workflow.
+Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.
 
 ## Invocation
 
@@ -15,8 +15,6 @@
 | -------- | -------- | --------------------------------------------- |
 | `--step` | Yes      | Current step (starts at 1)                    |
 | `--n`    | No       | Number of categories to explore (default: 10) |
-
-Do NOT explore or analyze first. Run the script and follow its output.
 
 ## Determining N (category count)
 

```

**Documentation:**

```diff
--- a/skills/refactor/SKILL.md
+++ b/skills/refactor/SKILL.md
@@ -6,6 +6,10 @@
 # Refactor
 
 Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.
+
+<!-- The body shapes behavior after the skill has triggered, so it states the rule with its reason at
+normal volume. The frontmatter description is routing text matched against the user request; skills
+under-trigger, so its urgency is deliberate and stays. -->
 
 ## Invocation
 

```


**CC-M-009-008** (skills/arxiv-to-md/SKILL.md) - implements CI-M-009-008

**Code:**

```diff
--- a/skills/arxiv-to-md/SKILL.md
+++ b/skills/arxiv-to-md/SKILL.md
@@ -11,4 +11,4 @@
 
 <invoke working-dir=".claude/skills/scripts" cmd="python3 -m skills.arxiv_to_md.main --step 1" />
 
-Do NOT explore or analyze first. Run the script and follow its output.
+Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.

```

**Documentation:**

```diff
--- a/skills/arxiv-to-md/SKILL.md
+++ b/skills/arxiv-to-md/SKILL.md
@@ -12,3 +12,7 @@
 <invoke working-dir=".claude/skills/scripts" cmd="python3 -m skills.arxiv_to_md.main --step 1" />
 
 Run the script first and follow its output; it orchestrates the work, so exploring or analyzing beforehand duplicates its steps.
+
+<!-- The body shapes behavior after the skill has triggered, so it states the rule with its reason at
+normal volume. The frontmatter description is routing text matched against the user request; skills
+under-trigger, so its urgency is deliberate and stays. -->

```


### Milestone 10: Documentation sync for the effort lever and removed constants

**Files**: README.md, skills/README.md, skills/scripts/skills/lib/workflow/README.md, skills/scripts/skills/lib/workflow/ast/README.md

**Requirements**:

- README.md Cost-Effective Delegation names effort as the first cost lever beside model tier (M13)
- skills/README.md subagent.py section documents the effort parameter on the three dispatch functions and on the task_tool_instruction building block, names EFFORT_LEVELS and its home in lib/workflow/constants.py, and describes parallel_constraint as the one-message rule
- lib/workflow/README.md CLI Entry section no longer describes THINKING_EFFICIENCY injection; Prompt Constants no longer lists the return budget and lists EFFORT_LEVELS
- ast/README.md dispatch examples and the node table mention the effort field

**Acceptance Criteria**:

- grep -n 'THINKING_EFFICIENCY\|return token budget\|MANDATORY_PARALLEL' README.md skills/README.md skills/scripts/skills/lib/workflow/README.md skills/scripts/skills/lib/workflow/ast/README.md returns nothing
- README.md contains 'effort' in the Cost-Effective Delegation section; skills/README.md documents 'effort' for subagent_dispatch, template_dispatch, roster_dispatch and task_tool_instruction
- cd skills/scripts && uvx --with pydantic --with hypothesis pytest tests/ -v is not affected (documentation only); the suite still passes

**Tests**:

- manual: read each changed section against the code it describes (subagent.py signatures, dispatch.py fields, cli.py step-1 branch)

#### Code Intent

- **CI-M-010-001** `README.md::Cost-Effective Delegation`: The paragraph states that the orchestrator delegates on two axes: effort (low to max, the primary cost lever on current models, set per agent in frontmatter and per dispatch through the Task tool) and model tier (Haiku, Sonnet, Fable, Opus); prompts are injected just in time; escalation on recurring QR failures raises effort before model (M13). (refs: DL-004, DL-002)
- **CI-M-010-002** `skills/README.md::subagent.py`: The three dispatch signatures show effort=None; the building-block line reads 'task_tool_instruction(agent_type, model, effort=None) -- how to use the Task tool'; a sentence names EFFORT_LEVELS (defined in lib/workflow/constants.py, re-exported by the prompts package) and the ValueError; 'parallel_constraint(count) -- one-message dispatch rule' replaces the MANDATORY_PARALLEL wording (M11, M13). (refs: DL-004, DL-006)
- **CI-M-010-003** `skills/scripts/skills/lib/workflow/README.md::CLI Entry (cli.py)`: The sentence about THINKING_EFFICIENCY injection is removed; the paragraph starts with the Serena preamble injection. In Prompt Constants (constants.py), 'the sub-agent return token budget' is removed from the list and 'the EFFORT_LEVELS tuple shared by the plain-text and AST dispatch layers' is added (H1, M8, M13). (refs: DL-003, DL-005, DL-004)
- **CI-M-010-004** `skills/scripts/skills/lib/workflow/ast/README.md::Dispatch Node Types`: The RosterDispatchNode example shows effort="low" and a sentence after the examples states that effort is optional, validated against EFFORT_LEVELS, and rendered as an explicit omit line when unset (M13). (refs: DL-004)

#### Code Changes

**CC-M-010-001** (README.md)

**Documentation:**

```diff
--- a/README.md
+++ b/README.md
@@ -100,13 +100,17 @@
 
 ### Cost-Effective Delegation
 
-The orchestrator delegates to smaller agents -- Haiku for straightforward tasks,
+The orchestrator delegates on two axes. Effort (low, medium, high, xhigh, max)
+is the primary cost lever on current models: it sets how much a sub-agent
+thinks and how far it carries a task before reporting back. It is set per
+agent in frontmatter and per dispatch through the Task tool's `effort`
+parameter. Model tier is the second axis -- Haiku for straightforward tasks,
 Sonnet for moderate complexity. Prompts are injected just-in-time, giving
 smaller models precisely the guidance they need at each step.
 
-When quality review fails or problems recur, the orchestrator escalates to
-higher-quality models. Expensive models are reserved for genuine ambiguity, not
-routine work.
+When quality review fails or problems recur, the orchestrator raises effort
+first and escalates to higher-quality models after that. Expensive models are
+reserved for genuine ambiguity, not routine work.
 
 ## Does This Actually Work?
 

```


**CC-M-010-002** (skills/README.md)

**Documentation:**

```diff
--- a/skills/README.md
+++ b/skills/README.md
@@ -11,6 +11,44 @@
 Example:
 
 <invoke working-dir=".claude/skills/scripts" cmd="python3 -m skills.problem_analysis.analyze --step 1" />
+
+## Prompt Register
+
+Prompt text reaches a model through three surfaces with different lifetimes:
+agent definitions (`agents/*.md`) load on every invocation, script step text
+reaches a sub-agent as Bash stdout, and dispatch prompts are read by the
+orchestrator. Rules that apply across them:
+
+- **Register is a signal.** Capitalized emphasis (CRITICAL, NEVER, MANDATORY)
+  makes current models rigid and hedging. A rule keeps its reason and loses
+  its volume. A deletion needs a documented model behavior behind it, not
+  brevity.
+- **Trigger text and behavior text look identical to grep.** SKILL.md
+  frontmatter `description` is routing text matched against the user request;
+  skills under-trigger, so its urgency stays. The body is read after
+  triggering and shapes behavior, so it states the rule with its reason at
+  normal volume.
+- **Fragile bridges keep their exact requirements.** The invoke block (working
+  directory, command, copy-unchanged, first-action sentence), the
+  one-message parallel dispatch rule, the PASS/FAIL first line and the Script
+  Invocation section of each agent are the harness contract. Rewrites change
+  tone and add the reason; they never drop a requirement. The Script
+  Invocation section also pre-authorizes script stdout as an instruction
+  channel, which Sonnet otherwise treats as injection. Guard tests in
+  `tests/test_prompt_register.py` and `tests/test_dispatch_prompts.py` pin
+  these requirements.
+- **Sub-agents are unattended.** Their only channel to the user is the
+  `<needs_user_input>` relay, so each agent's autonomy paragraph names it as
+  the one sanctioned stop. The orchestrator owns `AskUserQuestion`, so its
+  constant never says the user cannot answer.
+- **Prose does not shorten adaptive thinking.** Effort (agent frontmatter or
+  the dispatch `effort` line) is the control, so thinking-length instructions
+  and numeric return caps are absent; return size is bounded by writing detail
+  to files and returning status and metadata.
+- **Removal is a hypothesis.** Each deleted block rested on documented model
+  behavior, not a measured regression here. After a register change, run a
+  short planner session and re-add the smallest form of a block if behavior
+  regresses (for example, raise `effort` to `high` if verification drops).
 
 ## File Organization: The "Book" Pattern
 
@@ -547,15 +585,21 @@
 
 Three dispatch patterns for spawning sub-agents via the Task tool:
 
-- `subagent_dispatch(agent_type, command, prompt="", model=None)` -- single sequential dispatch
-- `template_dispatch(agent_type, template, targets, command, ...)` -- parallel SIMD (same template, N targets with $var substitution)
-- `roster_dispatch(agent_type, agents, command, shared_context="", ...)` -- parallel MIMD (shared context + unique tasks)
+- `subagent_dispatch(agent_type, command, prompt="", model=None, effort=None)` -- single sequential dispatch
+- `template_dispatch(agent_type, template, targets, command, ..., effort=None)` -- parallel SIMD (same template, N targets with $var substitution)
+- `roster_dispatch(agent_type, agents, command, shared_context="", ..., effort=None)` -- parallel MIMD (shared context + unique tasks)
+
+`effort` is the Task tool's `effort` parameter. Valid values are the
+`EFFORT_LEVELS` tuple defined in `lib/workflow/constants.py` and re-exported
+by the prompts package; any other value raises `ValueError`. When `effort` is
+`None` the rendered text tells the orchestrator to omit the parameter, so a
+value set for an earlier dispatch does not carry forward.
 
 Building blocks (also exported):
 
-- `task_tool_instruction(agent_type, model)` -- how to use Task tool
+- `task_tool_instruction(agent_type, model, effort=None)` -- how to use Task tool
 - `sub_agent_invoke(cmd)` -- command the spawned agent runs
-- `parallel_constraint(count)` -- MANDATORY_PARALLEL enforcement
+- `parallel_constraint(count)` -- one-message dispatch rule
 
 ### step.py
 

```


**CC-M-010-003** (skills/scripts/skills/lib/workflow/README.md)

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/README.md
+++ b/skills/scripts/skills/lib/workflow/README.md
@@ -104,11 +104,7 @@
 
 `mode_main()` is the standard entry point for mode scripts: parses `--step`
 plus QR args, calls the script's `get_step_guidance()`, and prints via
-`format_step()`. It injects `THINKING_EFFICIENCY` (terse-thinking mandate) on
-step 1 only -- once per workflow is enough; repeating it every step wastes
-tokens.
-
-`mode_main()` also injects the Serena REPL policy preamble on step 1,
+`format_step()`. It injects the Serena REPL policy preamble on step 1,
 skipping router hand-offs (guidance carrying `dispatch_to`) because the
 execute script's own step 1 injects in the same sub-agent turn. Both
 preambles share `SERENA_POLICY` and differ only in the role clauses:
@@ -174,8 +170,8 @@
 
 QR-related and dispatch-related prompt constants live in the lib layer so
 prompt builders can use them without depending on planner. Includes the HITL
-question-batching guidance, the sub-agent return token budget, and the
-question relay constants below.
+question-batching guidance, the `EFFORT_LEVELS` tuple shared by the
+plain-text and AST dispatch layers, and the question relay constants below.
 
 ### Quality Docs (quality_docs.py)
 

```


**CC-M-010-004** (skills/scripts/skills/lib/workflow/ast/README.md)

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/ast/README.md
+++ b/skills/scripts/skills/lib/workflow/ast/README.md
@@ -118,10 +118,17 @@
     agents=("Task 1...", "Task 2...", "Task 3..."),
     command='python3 -m skills.subagent --step 1',
     model="sonnet",
+    effort="low",
 )
 xml = render_roster_dispatch(node)
 ```
 
+`effort` is optional on all three dispatch nodes (default `None`) and is
+validated against `EFFORT_LEVELS` from `lib/workflow/constants.py`; any other
+value raises `ValueError` at construction. The renderers always emit an
+effort line: the value when set, an explicit omit line when unset, so an
+effort chosen for one dispatch does not carry into the next.
+
 `targets` and `agents` are tuples (frozen dataclass fields). Substitution
 happens at render time via `string.Template`, so the LLM sees N final
 prompts, not substitution instructions.

```


## Execution Waves

- W-001: M-001, M-002, M-004, M-005, M-006, M-008, M-009
- W-002: M-003, M-007
- W-003: M-010
