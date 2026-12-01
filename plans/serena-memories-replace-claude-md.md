<!-- planner-state: state_dir=/tmp/planner-2xggt44r plan_id=217c5da4-3359-4bd5-8a14-d63ade850c2d created_at=2026-10-18T14:50:19.837762 -->
# Plan

## Overview

claude-config's two-file-per-directory convention assumes Claude Code auto-loads nested CLAUDE.md files, but Claude Code triggers that load only on host Read/Write/Edit or single-file cat/head; the Serena-first navigation policy routes code reads through mcp__serena__serena_repl, which never triggers it (verified 2026-10-18). Agents therefore pay ~1.3k tokens per 3-level path in explicit ancestor-chain reads, and 52 index files plus ~2,600 lines of maintenance machinery (documentation.md, doc-sync, technical_writer/*.py, {plan,impl}_docs_qr_*.py) keep an index that is not delivered where it is needed.

**Approach**: Serena project memories become the navigation-index tier: mem:core is the graph root and each directory with non-obvious content owns a <project-relative-dir>/core (relative to the Serena project root per DL-013) memory (dense WHAT/WHEN bullets, mem: references carrying when-to-read, per Serena's mem:memory_maintenance). Subdirectory CLAUDE.md files are deleted; root CLAUDE.md and README.md are unchanged and remain the Serena-less baseline. The technical-writer impl-docs pass (provably a single dispatch after impl-code QR) is the one sub-agent memory writer, granted through a third preamble constant SERENA_DOCS_PREAMBLE and a SERENA_MEMORY_WRITE_METHODS tuple mirrored in conventions/code-navigation.md and guarded by test_serena_policy.py. impl-docs QR verifies the index read-only. doc-sync is retired; bootstrap is Serena onboarding or the codebase-analysis synthesize step persisting findings in the main session.

## Planning Context

### Decision Log

| ID | Decision | Reasoning Chain |
|---|---|---|
| DL-001 | Serena project memories (mem:core graph root, per-directory <path>/core topic memories) are the navigation-index tier; subdirectory CLAUDE.md files do not exist in claude-config | code-navigation.md routes every code read through serena_repl -> Claude Code triggers nested CLAUDE.md loading only on host Read/Write/Edit or single-file cat/head, never on MCP calls (verified 2026-10-18) -> nested indexes reach context only through explicit ancestor-chain reads (~1.3k tokens per 3-level path) plus ~2,600 lines of maintenance machinery -> initial_instructions already delivers memory names to every sub-agent at zero marginal cost and mem:core carries the when-to-read triggers -> discoverability becomes explicit and the index machinery collapses to one memory pass |
| DL-002 | The technical-writer exec_docs_execute.py and exec_docs_qr_fix.py runs are the one sub-agent memory writer; they update the index memories for modified directories during impl-docs | executor.py step 6 (impl-docs-work) is execute_dispatch_step(agent=technical-writer) whose handler (shared/steps.py) emits exactly one subagent_dispatch and, unlike step 2, carries no PARALLEL post_dispatch lines -> step 9 is qr_route_step(work_step=6, fix_target=AgentRole.TECHNICAL_WRITER), so a FAIL verdict re-enters the same step 6 handler in fix mode (build_fix_mode_output, again one subagent_dispatch) -> the orchestrator is the main session and blocks on that single Task call; orchestrator scripts contain no Serena text (test_orchestrators_do_not_inject), so it issues no s.mem writes while the technical-writer runs -> technical_writer/*.py contain no subagent_dispatch or Task text (grep verified), so the docs run spawns no nested writer -> at any instant during impl-docs exactly one process can write memories, so the single-writer invariant holds without an orchestrator relay -> the same post-implementation pass that maintained CLAUDE.md keeps the memory index current, so the index does not rot when the planner is used |
| DL-003 | The grant lives in a third preamble constant SERENA_DOCS_PREAMBLE (SERENA_EDIT_ROLE_RULE plus SERENA_MEMORY_WRITE_RULE); cli.py _serena_preamble_for selects it for technical_writer exec_* scripts and keeps SERENA_EDIT_PREAMBLE for developer exec_* scripts | developer and technical_writer exec_* scripts share SERENA_EDIT_PREAMBLE -> a memory-write clause placed there reaches wave-parallel developer sub-agents -> that breaks the single-writer invariant by instruction -> skills/README.md forbids prompt-fragment builder functions in the shared lib but allows constants -> one more precomposed constant keeps developer text unchanged and the grant reaches only the proven-sequential role |
| DL-004 | mem.write_memory, mem.edit_memory, mem.rename_memory and mem.delete_memory form a new SERENA_MEMORY_WRITE_METHODS tuple; SERENA_SUBAGENT_DENIED_METHODS holds mem.onboarding alone | test_method_tuples_partition_real requires disjoint tuples whose union is the 26 non-cfg facade methods -> a method cannot be both denied and granted -> the four write methods need their own tuple and the convention names each as s.mem.<method> in a Memory Writes table -> onboarding stays main-session only because Serena runs it at most once per conversation and it rewrites the graph root |
| DL-005 | The doc-sync skill is deleted; bootstrap of a project's memory graph is Serena's built-in onboarding (main session) or the codebase-analysis skill, whose synthesize step persists findings as memories; README.md audits are a manual task | doc-sync's workflow is a CLAUDE.md hierarchy audit -> that hierarchy no longer exists -> Serena ships mem:memory_maintenance and s.mem.onboarding for exactly this bootstrap -> codebase-analysis step 4 runs in the main session, the permitted writer, with a complete structure/patterns/decisions summary in hand -> persisting that summary covers bootstrap without a parallel skill to keep in sync |
| DL-006 | README.md remains the only committed carrier of invisible knowledge; memories hold the index plus durable conventions; root CLAUDE.md keeps its launch-loaded role (commands, @claude-env.md import) | memories live under .serena/memories, gitignored in both repos -> a fresh clone or a Serena-less host starts with no memories -> root CLAUDE.md and README.md must carry enough for any session (code-navigation.md Fallback) -> only the index role moves; README.md content and format are unchanged |
| DL-007 | All 64 subdirectory CLAUDE.md files in claude-config are deleted: the 62 listed in M-005 plus the two under skills/doc-sync, which M-004 removes together with that directory; skills/prompt-engineer/papers/** stubs are included | no .py file reads CLAUDE.md content at runtime (11 files mention it in prompt text only, verified by grep) -> prompt_engineer/optimize.py forbids reading papers/** so those stubs are unreachable -> deletion breaks no script and the pytest suite has no file-presence check on them -> find . -mindepth 2 -name CLAUDE.md lists 64 files today; 62 + 2 (doc-sync) reconciles the M-005 list with the on-disk count |
| DL-008 | Agent Convention References rows for code quality point to conventions/code-quality/README.md | architect, developer and quality-reviewer cite conventions/code-quality/CLAUDE.md for the Applicability Quick Reference -> that file is deleted -> conventions/code-quality/README.md already carries the identical Applicability Matrix -> repointing the uri keeps the reference resolvable with no new file |
| DL-009 | plan_scope documentation companions are README.md paths only | companions exist because docs-phase fixes touch files no milestone lists -> memory writes land in .serena/memories, outside the git tree the scope check compares -> only README.md beside scoped files remains a legitimate unlisted edit path |
| DL-010 | impl-docs QR verifies the memory index read-only through s.mem.read_memory against mem:memory_maintenance style rules: a <dir>/core memory exists for each modified directory, entries are dense bullets with WHAT/WHEN, mem: references carry when-to-read in the referring text, and no memory describes when to read itself | quality-reviewer is read-only and memory reads are in its grant -> Serena already defines the memory style in mem:memory_maintenance -> adopting those rules as the check list avoids a second format spec that could drift from Serena's own |
| DL-011 | When mcp__serena__serena_repl is unavailable, the technical-writer skips memory work and reports Index: SKIPPED: no Serena; README.md work proceeds | claude-config is global configuration and most plain hosts have no Serena -> an unconditional memory step would stall the docs pass -> an explicit SKIPPED value keeps the output block parseable and the fallback baseline (root CLAUDE.md + README.md) intact |
| DL-012 | Index memory naming: mem:core is the graph root listing top-level directories; each directory that has a README.md or a non-obvious file set owns <project-relative-dir>/core, where <project-relative-dir> is the directory path relative to the Serena project root (the directory holding .serena/) as fixed by DL-013 -- not the git repository root; memories reference README.md by path for invisible knowledge | mem:memory_maintenance says topic folders mirror project structure -> a path relative to the Serena project root (DL-013: one .serena/memories namespace per project, so a repository that is a subtree keeps its subtree prefix, e.g. claude-config/skills/planner/core) makes the technical-writer lookup deterministic (modified directory -> nearest .serena/ -> relative path + /core) and keeps s.mem.list_memories(topic) useful per directory -> s.mem.rename_memory keeps mem: references intact when directories move -> for a standalone clone project root and repo root coincide so the short names remain |
| DL-013 | Index memory names are directory paths relative to the Serena project root (the directory holding .serena/), not the git repository root; when a repository is a subtree of the Serena project the name carries the subtree prefix (claude-config/skills/planner/core in this container, where /workspace is the project and claude-config an ignored subtree); the technical-writer and the bootstrap step derive the name by walking up from the modified directory to the nearest .serena/ directory | memories are stored and listed per Serena project (one .serena/memories tree per project root) -> two repositories inside one project share one namespace, so repo-relative names such as skills/core from claude-config would collide with or be indistinguishable from the host project's own directory memories (claude-env resources/core) -> project-root-relative names are unique within the namespace and mem: references resolve against the same root that s.mem.list_memories(topic) uses -> the lookup rule (modified directory -> nearest .serena/ -> relative path + /core) is deterministic for the technical-writer and for codebase-analysis without new configuration; for a standalone clone the project root and the repo root coincide, so the common case keeps the short names |
| DL-014 | Project memories sit in Tier 2 beside root CLAUDE.md and README.md in every agent Convention Hierarchy table (previously Tier 3 read-only); inside Tier 2 the committed README.md overrides memory content on conflict, and memories carry index and durable conventions only | the subdirectory CLAUDE.md index was Tier 2 project documentation -> memories take over exactly that index role, so leaving them in Tier 3 would let .claude/conventions/ override the project's own navigation index, inverting the hierarchy the index feeds -> memories are machine-local and may be stale after a pull while README.md is committed with the code -> README.md must win inside the tier, and the quality-reviewer escalation item (memory index contradicts README.md) surfaces the conflict instead of letting a stale memory override -> the promotion changes precedence only relative to conventions, which project docs already overrode before this plan |

### Rejected Alternatives

| Alternative | Why Rejected |
|---|---|
| .claude/rules/ path-scoped rules as the replacement index | Same host-trigger limitation: loads only on host Read/Write/Edit or cat/head of a matching file; serena_repl reads never trigger it, so it inherits the failure being fixed (ref: DL-001) |
| Keep subdirectory CLAUDE.md files and instruct agents to Read them explicitly | Status quo tax: ~1.3k tokens per 3-level path per agent run and 52 files / ~2,600 lines of maintenance machinery remain (ref: DL-001) |
| Move README.md invisible knowledge into memories as well | Memories are gitignored in both repos and invisible in the tree; README.md stays committed and shared, so only the index role moves (ref: DL-006) |
| Technical-writer returns a MEMORY DELTA that the orchestrator/main session applies | User chose direct writes; the impl-docs dispatch is a single technical-writer after impl-code QR, so the single-writer invariant holds without a relay step and its extra protocol (ref: DL-002) |
| Add the memory-write clause to SERENA_EDIT_PREAMBLE | Developer exec_* scripts share that preamble and run wave-parallel; the clause would reach multiple concurrent writers (ref: DL-003) |
| Convert doc-sync into a memory-sync skill | User chose retirement; Serena's built-in onboarding plus codebase-analysis persistence cover bootstrap, and README.md audits become manual (ref: DL-005) |
| Keep skills/prompt-engineer/papers/**/CLAUDE.md as paper-index stubs | optimize.py forbids reading papers/**; no script or agent consumes them (ref: DL-007) |
| Commit .serena/memories to git as part of this plan | Orthogonal decision with .gitignore allowlist and claude-env .claudeproject implications; deferred (ref: DL-006) |

### Constraints

- Edit /workspace/claude-config only, never /home/codeuser/.claude (live copy is overwritten by git pull --rebase at container launch)
- Exactly one memory writer at any time: technical-writer impl-docs runs (exec_docs_execute.py, exec_docs_qr_fix.py) or the main session; no other sub-agent calls s.mem write methods; no sub-agent calls s.mem.onboarding
- skills/scripts/tests/test_serena_policy.py stays green: bidirectional s.<facade>.<method> sync between code-navigation.md and prompts/serena.py tuples, only mcp__serena__serena_repl and mcp__serena__initial_instructions named anywhere, FORBIDDEN_PHRASES absent from skill scripts, preambles brace-free
- cd skills/scripts && pytest tests/ -v passes with only pytest + hypothesis (no YAML parser, no Serena import)
- Serena fallback preserved: root CLAUDE.md + README.md remain the knowledge source when mcp__serena__serena_repl is unavailable after one ToolSearch
- conventions/documentation.md stays the single authoritative doc-format spec; skills/README.md forbids prompt-fragment builder functions in the shared lib (constants only)
- Do not add claude-env.md to the .gitignore allowlist or touch the @claude-env.md import line in root CLAUDE.md
- Memory content follows Serena's mem:memory_maintenance: mem:core as graph root, mem:name references in backticks with when-to-read in the referring text, topic folders, dense bullets, no when-to-read inside the memory
- Out of scope: nested CLAUDE.md cleanup in claude-env (/workspace/resources/**), developer diff-to-symbol-edit migration, refactor/incoherence grep changes, committing memories to git, root CLAUDE.md and README.md roles
- claude-config .gitignore is an allowlist (ignore by default, !dir/** entries): a new tracked file or directory needs an allowlist entry, while deleting tracked files under an allowlisted directory (the 64 CLAUDE.md files, skills/doc-sync/) needs no .gitignore change; this plan adds no new tracked path and .serena/ stays ignored by the default rule
- SERENA_READ_PREAMBLE, SERENA_EDIT_PREAMBLE and the new SERENA_DOCS_PREAMBLE are brace-free plain strings (test_preambles_have_no_braces iterates all three)

### Known Risks

- **A Serena-less host runs the impl-docs pass with no memory capability, leaving the index unmaintained for that repository**: Technical-writer reports Index: SKIPPED: no Serena and completes README.md work; root CLAUDE.md + README.md are the documented baseline
- **claude-config's own memory graph does not exist after this plan (memories are gitignored and no sub-agent may bootstrap them), so sessions on a fresh clone see no index**: README.md Memory Index Bootstrap section: run Serena onboarding or the codebase-analysis skill in the main session once per clone; root CLAUDE.md + README.md carry the baseline meanwhile
- **A future change to executor.py that parallelizes the impl-docs dispatch silently voids the single-writer proof**: code-navigation.md Role Rules state the proof explicitly (one dispatch at executor step 6 after impl-code QR; step 9 routes fixes back to step 6 with the technical-writer as target) and tests/test_serena_policy.py pins the shape structurally: test_impl_docs_dispatch_is_single_writer renders executor step 6 and asserts exactly one technical-writer Task block and no PARALLEL text, plus no subagent_dispatch in technical_writer/*.py; test_impl_docs_route_returns_to_step_6 asserts the step 9 fix route targets step 6 / technical-writer. Parallelizing the dispatch fails CI and forces the grant to be revisited
- **Deleting conventions/code-quality/CLAUDE.md breaks agent uri references**: All three agent rows repoint to conventions/code-quality/README.md, which already carries the Applicability Matrix; grep acceptance criterion in M-002
- **Memory names in prose (s.mem.write_memory etc.) in scripts or agents trip the hallucination or sync tests**: Only code-navigation.md and the preambles are scanned by FACADE_METHOD_PATTERN; the mcp__serena__ scan only checks tool names; serena CLI text (serena memories check) is safe
- **/workspace/.serena/memories already holds five stale memories (docker-env/*, docker_c_dev_env/* from April 2026) and no mem:core; the first bootstrap and the first impl-docs run on this workspace operate over a stale graph, and the technical-writer could reference or extend stale topics**: Bootstrap (README.md Memory Index Bootstrap; codebase-analysis PERSIST block) lists pre-existing memories, builds mem:core fresh, reports every memory unreachable from mem:core as a stale candidate and deletes only after user confirmation in the main session; `serena memories check` catches dangling references; the technical-writer touches only <dir>/core names derived from modified directories and mem:core, never pre-existing topics

## Invisible Knowledge

### System

Knowledge hierarchy after this plan: root CLAUDE.md (launch-loaded: commands, top-level index, @claude-env.md import) -> Serena project memories under .serena/memories (mem:core graph root -> <project-relative-dir>/core (relative to the Serena project root per DL-013) per directory; names delivered by initial_instructions to every session; read on demand) -> README.md per directory (committed invisible knowledge). Writers: main session (bootstrap via s.mem.onboarding or codebase-analysis synthesize) and the technical-writer impl-docs dispatch (executor step 6, single). Readers: every role. Policy surfaces kept in lockstep by test_serena_policy.py: conventions/code-navigation.md prose, prompts/serena.py tuples and three preambles (READ, EDIT, DOCS), cli.py selection by role/leaf.

### Invariants

- Exactly one memory writer at any time; sub-agents other than the technical-writer impl-docs run read only; races between parallel writers corrupt shared memory silently
- README.md is the only committed, human-visible carrier of invisible knowledge; memories are an index plus durable conventions, never a replacement for README.md content
- conventions/code-navigation.md and prompts/serena.py stay in lockstep: every s.<facade>.<method> in prose exists in a tuple and vice versa; tuples are disjoint and cover the 26 non-cfg facade methods
- The three preambles are brace-free plain strings; SERENA_POLICY's first line opens every variant (test_leaf_scripts_inject anchor)
- Root CLAUDE.md + README.md suffice on any host; no step stalls when mcp__serena__serena_repl is unavailable after one ToolSearch
- Memory style follows mem:memory_maintenance: mem:core root, mem:name references with when-to-read in the referring bullet, no when-to-read inside a memory, dense bullets, ~200 tokens per index memory
- claude-config .gitignore is an allowlist: adding any tracked file outside the allowlisted directories requires a !entry; deletions never do; .serena/ and claude-env.md stay ignored
- Index memory names are relative to the Serena project root (nearest .serena/), so a repository nested inside a larger Serena project carries its subtree prefix; the standalone-clone case keeps short names
- Within Tier 2, committed README.md beats memory content on conflict; memories are machine-local and may lag the checkout

### Tradeoffs

- Memories are machine-local (gitignored): a fresh clone has no index until onboarding or codebase-analysis runs; accepted because root CLAUDE.md + README.md guarantee a baseline and committing memories is a separate decision
- Memories are not path-triggered; agents must decide to read them. Mitigation: memory names arrive with initial_instructions and mem:core bullets carry the when-to-read triggers (same WHAT/WHEN contract as the old tables)
- A third preamble constant (DOCS) instead of a clause in the shared EDIT preamble: slightly more constants to keep in sync, in exchange for never showing a memory-write grant to wave-parallel developer runs
- doc-sync retired rather than converted: repository-wide README.md audits become manual; accepted because the planner's impl-docs pass maintains the index incrementally and Serena's onboarding covers bootstrap
- The technical-writer writes memories directly (no orchestrator relay): simpler protocol, relying on the executor's single-dispatch structure as the concurrency proof
- Memories promoted from Tier 3 to Tier 2 to replace the CLAUDE.md index at the same precedence; the stale-after-pull exposure is bounded by the README.md-wins rule and by the quality-reviewer escalation on memory/README.md conflicts

## Milestones

### Milestone 1: Serena policy: memory index tier and technical-writer memory-write grant

**Files**: conventions/code-navigation.md, skills/scripts/skills/lib/workflow/prompts/serena.py, skills/scripts/skills/lib/workflow/cli.py, skills/scripts/tests/test_serena_policy.py

**Flags**: needs-rationale

**Requirements**:

- code-navigation.md names memories as the navigation-index tier and the technical-writer exec_docs_* runs as the one sub-agent memory writer
- serena.py exposes SERENA_MEMORY_WRITE_METHODS and SERENA_DOCS_PREAMBLE as brace-free constants
- cli.py injects SERENA_DOCS_PREAMBLE for technical_writer exec_* scripts and SERENA_EDIT_PREAMBLE for developer exec_* scripts
- test_serena_policy.py checks the six-tuple partition and the three-variant injection

**Acceptance Criteria**:

- cd skills/scripts && pytest tests/test_serena_policy.py -v passes
- every s.<facade>.<method> in code-navigation.md is in a serena.py tuple and vice versa
- SERENA_DOCS_PREAMBLE contains SERENA_EDIT_ROLE_RULE and the memory-write clause and SERENA_EDIT_PREAMBLE does not contain the clause
- mode_main at step 1 for skills.planner.technical_writer.exec_docs_qr_fix prints SERENA_DOCS_PREAMBLE exactly once and for skills.planner.developer.exec_implement_execute prints SERENA_EDIT_PREAMBLE exactly once
- the words CLAUDE.md appear in SERENA_POLICY only as the root fallback reference
- test_impl_docs_dispatch_is_single_writer and test_impl_docs_route_returns_to_step_6 pass against the unmodified executor.py

**Tests**:

- unit: tests/test_serena_policy.py (extended) -- partition over six tuples with denied == {mem.onboarding}; docs preamble selected for technical_writer exec_* only; role clause containment for three variants; convention mentions every method incl. the four write methods
- structural: tests/test_serena_policy.py test_impl_docs_dispatch_is_single_writer (executor step 6 renders one technical-writer Task block, no PARALLEL text, technical_writer/*.py free of subagent_dispatch) and test_impl_docs_route_returns_to_step_6 (step 9 fix route targets step 6 / technical-writer)

#### Code Intent

- **CI-M-001-001** `conventions/code-navigation.md::Memory section`: Memory section holds two tables. Memory Reads: s.mem.list_memories (names arrive with initial_instructions; list a topic to see one directory's memories) and s.mem.read_memory (read mem:core first, then the <dir>/core memory the referring text points to). Memory Writes: s.mem.write_memory, s.mem.edit_memory, s.mem.rename_memory, s.mem.delete_memory with the use-when text 'technical-writer exec_docs_* runs only: update <dir>/core and the mem:core reference for each modified directory'. Prose states: memories are the project's navigation index, Tier 2 beside root CLAUDE.md and README.md when Serena is present (inside Tier 2 the committed README.md wins over memory content on conflict because memories are machine-local and may be stale; absent memories fall back to root CLAUDE.md + README.md); mem:core is the graph root; memory names are listed by initial_instructions; memory style follows Serena's built-in mem:memory_maintenance (dense bullets, mem: references with when-to-read in the referring text, topic folders mirroring paths). Naming rule: a directory memory is named by the directory's path relative to the Serena project root (the directory holding .serena/) plus /core, so a repository that is a subtree of the project carries the subtree prefix (claude-config/skills/planner/core); writers find the root by walking up from the modified directory to the nearest .serena/. (refs: DL-001, DL-004, DL-012, DL-013, DL-014)
- **CI-M-001-002** `conventions/code-navigation.md::Role Rules`: Role Rules table gains a technical-writer row text 'Edit-capable; memory writer during impl-docs (exec_docs_execute.py, exec_docs_qr_fix.py)'. The paragraph after the table states the single-writer rule and its proof: exactly one memory writer exists at any time; the technical-writer impl-docs pass qualifies because executor.py step 6 (execute_dispatch_step) emits one technical-writer dispatch after impl-code QR passes, step 9 (qr_route_step, work_step=6, fix_target=TECHNICAL_WRITER) re-enters that same single dispatch in fix mode, the orchestrating main session blocks on the Task call and issues no memory writes meanwhile, and the exec_docs_* scripts spawn no sub-agents; tests/test_serena_policy.py pins this shape (test_impl_docs_dispatch_is_single_writer), so any parallelization of step 6 fails the suite and must revisit the grant. Every other sub-agent reads memories only; no sub-agent calls s.mem.onboarding (main session, at most once per conversation). Preamble paragraph names the three preambles: SERENA_READ_ROLE_RULE, SERENA_EDIT_ROLE_RULE and SERENA_DOCS_PREAMBLE (edit rule plus SERENA_MEMORY_WRITE_RULE). (refs: DL-002, DL-003)
- **CI-M-001-003** `conventions/code-navigation.md::Sync and Sub-Agent Grants`: Sync section lists the seven constants SERENA_MCP_TOOLS, SERENA_READ_METHODS, SERENA_EDIT_METHODS, SERENA_MEMORY_READ_METHODS, SERENA_MEMORY_WRITE_METHODS, SERENA_SUBAGENT_DENIED_METHODS, SERENA_HOST_COVERED_METHODS and maps Memory Writes onto SERENA_MEMORY_WRITE_METHODS and the technical-writer row onto SERENA_DOCS_PREAMBLE. Sub-Agent Grants technical-writer rationale cell reads 'Fixes source comments and writes the memory index during documentation passes'. The Interface section's description of initial_instructions notes that its memory name list is the index entry point. (refs: DL-004)
- **CI-M-001-004** `skills/scripts/skills/lib/workflow/prompts/serena.py::SERENA_MEMORY_WRITE_METHODS / SERENA_SUBAGENT_DENIED_METHODS`: SERENA_MEMORY_WRITE_METHODS = ('mem.write_memory', 'mem.edit_memory', 'mem.rename_memory', 'mem.delete_memory') with a comment: granted to the technical-writer exec_docs_* runs alone because executor step 6 dispatches one technical-writer after impl-code QR; parallel writers would race. SERENA_SUBAGENT_DENIED_METHODS = ('mem.onboarding',) with its comment reduced to: main-session bootstrap only, Serena runs it at most once per conversation and it rewrites the graph root. Module docstring names the three preambles and the single-writer rationale. (refs: DL-003, DL-004)
- **CI-M-001-005** `skills/scripts/skills/lib/workflow/prompts/serena.py::SERENA_POLICY / SERENA_MEMORY_WRITE_RULE / SERENA_DOCS_PREAMBLE`: SERENA_POLICY memory lines read: 'Memories (s.mem.list_memories, s.mem.read_memory) are the project index: read mem:core first, then the directory memory its text points to; absent memories: root CLAUDE.md + README.md. Memory writes only when the role clause below grants them.' SERENA_MEMORY_WRITE_RULE is a brace-free string: 'MEMORY WRITER (impl-docs, single writer): s.mem.write_memory / s.mem.edit_memory / s.mem.rename_memory / s.mem.delete_memory update <dir>/core and the mem:core reference for each modified directory, following mem:memory_maintenance style; never s.mem.onboarding.' SERENA_DOCS_PREAMBLE = SERENA_POLICY + blank + SERENA_EDIT_ROLE_RULE + blank + SERENA_MEMORY_WRITE_RULE + blank + SERENA_LOAD_HINT + blank + SERENA_FALLBACK, with a comment stating why a third constant exists instead of a clause in SERENA_EDIT_PREAMBLE (developer exec_* shares that preamble and runs wave-parallel). SERENA_READ_PREAMBLE and SERENA_EDIT_PREAMBLE keep their structure and remain brace-free. (refs: DL-003, DL-011)
- **CI-M-001-006** `skills/scripts/skills/lib/workflow/cli.py::_serena_preamble_for`: Returns SERENA_DOCS_PREAMBLE when role == 'technical_writer' and leaf starts with 'exec_', SERENA_EDIT_PREAMBLE when role == 'developer' and leaf starts with 'exec_', SERENA_READ_PREAMBLE otherwise. Docstring explains the docs variant carries the memory-write clause because the impl-docs dispatch is single-writer while developer exec_* runs are wave-parallel. Import list includes SERENA_DOCS_PREAMBLE. (refs: DL-003)
- **CI-M-001-007** `skills/scripts/tests/test_serena_policy.py::partition, injection and role-clause tests`: Imports SERENA_MEMORY_WRITE_METHODS, SERENA_MEMORY_WRITE_RULE and SERENA_DOCS_PREAMBLE. POLICY_METHODS unions six tuples. test_method_tuples_partition_real iterates six groups and additionally asserts set(SERENA_SUBAGENT_DENIED_METHODS) == {'mem.onboarding'} and set(SERENA_MEMORY_WRITE_METHODS) == {'mem.write_memory','mem.edit_memory','mem.rename_memory','mem.delete_memory'}. test_mode_main_injection parametrization expects 'docs' for technical_writer exec_docs_qr_fix (SERENA_DOCS_PREAMBLE count == 1, SERENA_EDIT_PREAMBLE absent) and 'edit' for developer exec_implement_execute (SERENA_EDIT_PREAMBLE count == 1, SERENA_DOCS_PREAMBLE absent); read cases assert both other variants absent. test_role_clauses_select_variant asserts SERENA_MEMORY_WRITE_RULE in SERENA_DOCS_PREAMBLE, not in SERENA_READ_PREAMBLE, not in SERENA_EDIT_PREAMBLE, and SERENA_EDIT_ROLE_RULE in SERENA_DOCS_PREAMBLE. test_preamble_methods_are_known and test_preambles_have_no_braces and test_preambles_contain_load_hint_and_fallback iterate all three preambles. Module docstring names the three-variant selection. (refs: DL-003, DL-004)
- **CI-M-001-008** `skills/scripts/tests/test_serena_policy.py::test_impl_docs_dispatch_is_single_writer / test_impl_docs_route_returns_to_step_6`: Structural guard for the single-writer grant. test_impl_docs_dispatch_is_single_writer imports skills.planner.orchestrator.executor, calls get_step_guidance(6, None, state_dir=str(tmp_path)) and asserts the rendered actions contain exactly one Task dispatch block (the task_tool_instruction text for agent technical-writer appears once), no other agent type, and no 'PARALLEL' or 'multiple Task calls' text; it also asserts the technical_writer package sources (exec_docs*.py, plan_docs*.py) contain neither 'subagent_dispatch' nor 'Task(' so the docs run spawns no nested writer. test_impl_docs_route_returns_to_step_6 renders step 9 with a qr-impl-docs.json fixture holding one blocking failure and asserts the output routes to step 6 with the technical-writer as fix target (the step-6 command and 'technical-writer' appear; 'developer' does not). Docstrings state the WHY: these shapes are the premises of the memory-write grant in conventions/code-navigation.md; a parallel impl-docs dispatch would silently void it. (refs: DL-002, DL-004)

#### Code Changes

**CC-M-001-001** (conventions/code-navigation.md) - implements CI-M-001-001

**Code:**

```diff
--- a/conventions/code-navigation.md
+++ b/conventions/code-navigation.md
@@ -71,15 +71,42 @@
 
 ### Memory
 
-| Operation                | Use when                                          |
-| ------------------------ | ------------------------------------------------- |
-| `s.mem.list_memories`    | See what project knowledge the main session saved |
-| `s.mem.read_memory`      | Read one memory                                   |
-
-Memories (`.serena/memories/`) are project knowledge written by the main
-session. Sub-agents read them but never write them: parallel sub-agents
-writing the same memory would race. Memories are Tier 3 knowledge, below
-CLAUDE.md and README.md.
+Memory Reads:
+
+| Operation                | Use when                                                                 |
+| ------------------------ | ------------------------------------------------------------------------ |
+| `s.mem.list_memories`    | See memory names (they also arrive with `initial_instructions`); list a topic to see one directory's memories |
+| `s.mem.read_memory`      | Read `mem:core` first, then the `<dir>/core` memory the referring text points to |
+
+Memory Writes:
+
+| Operation                | Use when                                                                 |
+| ------------------------ | ------------------------------------------------------------------------ |
+| `s.mem.write_memory`     | technical-writer exec_docs_* runs only: update `<dir>/core` and the `mem:core` reference for each modified directory |
+| `s.mem.edit_memory`      | Same grant as `s.mem.write_memory`                                       |
+| `s.mem.rename_memory`    | Same grant as `s.mem.write_memory`                                       |
+| `s.mem.delete_memory`    | Same grant as `s.mem.write_memory`                                       |
+
+Memories (`.serena/memories/`) are the project's navigation index: Tier 2
+beside root CLAUDE.md and README.md when Serena is present. Claude Code loads
+a nested CLAUDE.md only when a host tool (Read, Write, Edit, or a
+single-file cat/head) touches a file in that directory, and `serena_repl`
+calls never trigger it, so a Serena-first workflow cannot rely on nested
+CLAUDE.md files for discoverability. `mem:core` is the graph root; memory
+names are listed by `initial_instructions`, so every agent sees them at no
+extra cost. Inside Tier 2 the committed README.md wins over memory content on
+conflict, because memories are machine-local and may be stale. When memories
+are absent, root CLAUDE.md + README.md are the knowledge source.
+
+Memory style follows Serena's built-in `mem:memory_maintenance`: dense
+bullets, `mem:name` references in backticks with the when-to-read guidance in
+the referring text, topic folders mirroring paths.
+
+Naming rule: a directory memory is named by the directory's path relative to
+the Serena project root (the directory holding `.serena/`) plus `/core`, so a
+repository that is a subtree of the project carries the subtree prefix
+(`claude-config/skills/planner/core`). Writers find the root by walking up
+from the modified directory to the nearest `.serena/`.
 
 ## Rules
 

```

**Documentation:**

```diff
--- a/conventions/code-navigation.md
+++ b/conventions/code-navigation.md
@@ -109,3 +109,11 @@
 from the modified directory to the nearest `.serena/`.
 
+Memory names are relative to the nearest `.serena/` project root, not the git
+root: two repositories in one Serena project share one memory namespace, so
+the name carries the repository directory when the repository is a subtree.
+
+A `mem:` pointer that resolves to no memory is skipped, not an error:
+memories are machine-local, so a fresh clone has no index until a bootstrap
+run writes one.
+
 ## Rules

```


**CC-M-001-002** (conventions/code-navigation.md) - implements CI-M-001-002

**Code:**

```diff
--- a/conventions/code-navigation.md
+++ b/conventions/code-navigation.md
@@ -137,17 +137,26 @@
 | quality-reviewer  | Read-only: same restrictions as architect               |
 | developer         | Edit-capable                                            |
 | debugger          | Edit-capable                                            |
-| technical-writer  | Edit-capable                                            |
-
-Every role reads memories only. Sub-agents never call `s.mem.write_memory`,
-`s.mem.edit_memory`, `s.mem.rename_memory`, `s.mem.delete_memory` or
-`s.mem.onboarding`; parallel sub-agents writing shared project memory would
-race and corrupt it.
+| technical-writer  | Edit-capable; memory writer during impl-docs (`exec_docs_execute.py`, `exec_docs_qr_fix.py`) |
+
+Exactly one memory writer exists at any time. The technical-writer impl-docs
+pass qualifies: `executor.py` step 6 (`execute_dispatch_step`) emits one
+technical-writer dispatch after impl-code QR passes, step 9 (`qr_route_step`,
+`work_step=6`, `fix_target=TECHNICAL_WRITER`) re-enters that same single
+dispatch in fix mode, the orchestrating main session blocks on the Task call
+and issues no memory writes meanwhile, and the `exec_docs_*` scripts spawn no
+sub-agents. `tests/test_serena_policy.py` pins this shape
+(`test_impl_docs_dispatch_is_single_writer`), so any parallelization of step 6
+fails the suite and must revisit the grant. Every other sub-agent reads
+memories only; parallel sub-agents writing shared project memory would race
+and corrupt it. No sub-agent calls `s.mem.onboarding`: it is a main-session
+bootstrap, run at most once per conversation.
 
 `serena_repl` is one fully privileged tool, so an allowlist cannot withhold
 editing or memory writes from a role. These rules are instruction, not
 enforcement. The step-1 preamble (`SERENA_READ_ROLE_RULE` /
-`SERENA_EDIT_ROLE_RULE`) carries them into every scripted run; debugger has
+`SERENA_EDIT_ROLE_RULE` / `SERENA_DOCS_PREAMBLE`, the edit rule plus
+`SERENA_MEMORY_WRITE_RULE`) carries them into every scripted run; debugger has
 no planner package and relies on this document.
 
 The read-only clause is written out as an explicit prohibition for the same

```

**Documentation:**

```diff
--- a/conventions/code-navigation.md
+++ b/conventions/code-navigation.md
@@ -152,3 +152,6 @@
 and corrupt it. No sub-agent calls `s.mem.onboarding`: it is a main-session
 bootstrap, run at most once per conversation.
+The main session may bootstrap memories itself (onboarding, codebase-analysis)
+but never while the impl-docs dispatch is running, because the single-writer
+invariant covers the main session as well.
 

```


**CC-M-001-003** (conventions/code-navigation.md) - implements CI-M-001-003

**Code:**

```diff
--- a/conventions/code-navigation.md
+++ b/conventions/code-navigation.md
@@ -36,6 +36,8 @@
   agents overwrite each other's variables.
 - `s.info("lsp")` and `s.info("edit.replace_content")` document signatures
   on demand.
+- The memory name list in the `initial_instructions` result is the entry
+  point to the memory index.
 - One `serena_repl` call per logical step: map a file, read the symbol and
   filter the result in one cell rather than one call per operation.
 - Methods with `max_answer_chars` cap their output; narrow the query rather
@@ -198,7 +200,7 @@
 | quality-reviewer  | none                             | Reviews, does not touch source files |
 | developer         | `Edit`, `Agent`                  | Implements; `Agent` (not the legacy `Task` alias -- DL-014) for wave-parallel sub-agent dispatch |
 | debugger          | `Edit`, `TodoWrite`              | Fixes bugs in place; `TodoWrite` because its steps require every modification logged before it is made and verified against that log at cleanup |
-| technical-writer  | `Edit`                           | Fixes source comments during documentation passes |
+| technical-writer  | `Edit`                           | Fixes source comments and writes the memory index during documentation passes |
 
 Every role keeps `Read`, `Glob`, `Grep`, `Bash`, `Write` and `ToolSearch`.
 Glob and Grep are the discovery tools, but some permission modes expose no
@@ -233,13 +235,15 @@
 
 `skills/lib/workflow/prompts/serena.py` mirrors this document as Python
 constants (`SERENA_MCP_TOOLS`, `SERENA_READ_METHODS`, `SERENA_EDIT_METHODS`,
-`SERENA_MEMORY_READ_METHODS`, `SERENA_SUBAGENT_DENIED_METHODS`,
-`SERENA_HOST_COVERED_METHODS`) because sub-agents driven by planner scripts
-obey the script's stdout during a run, not this file's prose.
+`SERENA_MEMORY_READ_METHODS`, `SERENA_MEMORY_WRITE_METHODS`,
+`SERENA_SUBAGENT_DENIED_METHODS`, `SERENA_HOST_COVERED_METHODS`) because
+sub-agents driven by planner scripts obey the script's stdout during a run,
+not this file's prose.
 Sections map one-to-one onto the constants: Sub-Agent Grants onto
 `SERENA_MCP_TOOLS`, Operation Map and Host-Covered Operations onto the
-method tuples, Role Rules onto the role clauses. The sync test and a human
-reader therefore see the same structure.
+method tuples (Memory Writes onto `SERENA_MEMORY_WRITE_METHODS`), Role Rules
+onto the role clauses (the technical-writer row onto `SERENA_DOCS_PREAMBLE`).
+The sync test and a human reader therefore see the same structure.
 Operations are named `s.<facade>.<method>` because that is how Serena's
 own manual names them, and one regex over that form needs no YAML parser
 and no Serena import, neither of which CI provides.

```

**Documentation:**

```diff
--- a/conventions/code-navigation.md
+++ b/conventions/code-navigation.md
@@ -38,4 +38,8 @@
   on demand.
 - The memory name list in the `initial_instructions` result is the entry
   point to the memory index.
+  Names cost nothing extra; read `mem:core` only when the task touches
+  project structure.
+  Memories, not nested CLAUDE.md files, carry the index: Serena-routed reads
+  never trigger Claude Code's nested CLAUDE.md auto-load.
 - One `serena_repl` call per logical step: map a file, read the symbol and

```


**CC-M-001-004** (skills/scripts/skills/lib/workflow/prompts/serena.py) - implements CI-M-001-004

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/serena.py
+++ b/skills/scripts/skills/lib/workflow/prompts/serena.py
@@ -3,10 +3,12 @@
 Mirrors conventions/code-navigation.md (Tier 3) as Python constants because
 sub-agents obey script stdout during planner runs, not agent prose; loading
 the convention via get_convention() would need a REGISTRY.yaml entry per
-role and cost ~400 tokens per step. Two precomposed preambles (read, edit)
-cover both variants; skills/README.md forbids prompt-fragment builder
-functions in the shared lib, so no serena_preamble(edit: bool) function
-exists here. tests/test_serena_policy.py enforces the mirror in both
+role and cost ~400 tokens per step. Three precomposed preambles (read, edit,
+docs) cover the variants: docs is the edit preamble plus the memory-write
+clause, selected for the technical-writer exec_* scripts alone because the
+impl-docs dispatch is the single memory writer. skills/README.md forbids
+prompt-fragment builder functions in the shared lib, so no
+serena_preamble(edit: bool) function exists here. tests/test_serena_policy.py enforces the mirror in both
 directions: every s.<facade>.<method> name in the tuples below appears in
 the convention, and every s.<facade>.<method> name in the convention or the
 preambles is one of these constants' entries.
@@ -58,15 +60,20 @@
     "mem.read_memory",
 )
 
-# Never called by a sub-agent: parallel sub-agents writing, renaming or
-# deleting the same memory would race and corrupt shared project knowledge.
-# No allowlist can withhold these from serena_repl, so the rule is stated in
-# the convention and repeated in the preamble.
-SERENA_SUBAGENT_DENIED_METHODS = (
+# Granted to the technical-writer exec_docs_* runs alone because executor step
+# 6 dispatches one technical-writer after impl-code QR; parallel writers would
+# race. No allowlist can withhold these from serena_repl, so the grant is
+# stated in the convention and carried by SERENA_DOCS_PREAMBLE only.
+SERENA_MEMORY_WRITE_METHODS = (
     "mem.write_memory",
     "mem.edit_memory",
     "mem.rename_memory",
     "mem.delete_memory",
+)
+
+# Main-session bootstrap only: Serena runs onboarding at most once per
+# conversation and it rewrites the graph root.
+SERENA_SUBAGENT_DENIED_METHODS = (
     "mem.onboarding",
 )
 

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/serena.py
+++ b/skills/scripts/skills/lib/workflow/prompts/serena.py
@@ -75,5 +75,6 @@
 # Main-session bootstrap only: Serena runs onboarding at most once per
 # conversation and it rewrites the graph root.
+# The tuple stays separate from the write tuple so no method is both granted and denied.
 SERENA_SUBAGENT_DENIED_METHODS = (
     "mem.onboarding",
 )

```


**CC-M-001-005** (skills/scripts/skills/lib/workflow/prompts/serena.py) - implements CI-M-001-005

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/serena.py
+++ b/skills/scripts/skills/lib/workflow/prompts/serena.py
@@ -98,13 +98,13 @@ SERENA_HOST_COVERED_METHODS = (
 # SHARED PROMPTS
 # ============================================================================
 
-# Shared core of both preambles. initial_instructions mints a fresh random
-# session id per call, and the REPL namespace persists per id, so each
-# sub-agent calls it for its own id; a shared id lets parallel agents
-# overwrite each other's variables. It also delivers Serena's manual, a cost
+# Shared core of the read, edit and docs preambles. initial_instructions
+# mints a fresh random session id per call, and the REPL namespace persists
+# per id, so each sub-agent calls it for its own id; a shared id lets
+# parallel agents overwrite each other's variables. It also delivers Serena's manual, a cost
 # of ~1.5k tokens per run accepted so this text stays compact. The first line
 # of SERENA_POLICY is the anchor test_leaf_scripts_inject matches, so it must
-# open both preambles. Examples are brace-free keyword calls:
+# open all three preambles. Examples are brace-free keyword calls:
 # the preambles are plain strings that are never .format()ed, and
 # test_preambles_have_no_braces guards that.
 SERENA_POLICY = (
@@ -116,8 +116,10 @@ SERENA_POLICY = (
     "    s.lsp.find_symbol(name_path, relative_path=path, include_body=True);\n"
     "    Read only for non-code files or a few lines after an overview.\n"
     "  References via s.lsp.find_referencing_symbols(name_path, path), never Grep.\n"
-    "  Memories (s.mem.list_memories, s.mem.read_memory) are read-only,\n"
-    "    Tier 3 below CLAUDE.md/README.md; never call an s.mem write method.\n"
+    "  Memories (s.mem.list_memories, s.mem.read_memory) are the project index:\n"
+    "    read mem:core first, then the directory memory its text points to;\n"
+    "    absent memories: root CLAUDE.md + README.md. Memory writes only when\n"
+    "    the role clause below grants them.\n"
     "  Host tools cover s.fs and s.shell: use Glob/Grep/Read/Bash instead.\n"
     "  One serena_repl call per logical step: chain overview, find_symbol and\n"
     "    filtering in code; the trailing expression is the result (no print).\n"
@@ -126,9 +128,10 @@ SERENA_POLICY = (
 
 # serena_repl is one tool for every operation, so a tools: allowlist cannot
 # withhold editing from a role and these clauses are the only lever.
-# mode_main selects the edit clause for exec_* scripts of developer and
-# technical_writer and the read clause for every other script; debugger has
-# no planner package and relies on its agent frontmatter plus the convention.
+# mode_main selects the edit clause for exec_* scripts of developer, the edit
+# clause plus the memory-write clause for exec_* scripts of technical_writer,
+# and the read clause for every other script; debugger has no planner package
+# and relies on its agent frontmatter plus the convention.
 SERENA_READ_ROLE_RULE = (
     "READ-ONLY RUN: no s.edit call, no s.fs.create_text_file, no s.shell;\n"
     "  report findings instead of changing source files."
@@ -142,6 +145,16 @@ SERENA_EDIT_ROLE_RULE = (
     "  Edit only for non-code files; s.lsp.get_diagnostics_for_file after edits."
 )
 
+# Memory writes are granted by clause rather than by SERENA_POLICY because
+# serena_repl cannot withhold them from a role. Brace-free: preambles are plain
+# strings that are never .format()ed.
+SERENA_MEMORY_WRITE_RULE = (
+    "MEMORY WRITER (impl-docs, single writer): s.mem.write_memory /\n"
+    "  s.mem.edit_memory / s.mem.rename_memory / s.mem.delete_memory update\n"
+    "  <dir>/core and the mem:core reference for each modified directory,\n"
+    "  following mem:memory_maintenance style; never s.mem.onboarding."
+)
+
 # Claude Code hands every sub-agent its MCP tools deferred behind ToolSearch,
 # allowlisted roles and the general-purpose leaf sub-agents (deepthink,
 # codebase_analysis, refactor) alike, so the hint is part of every preamble.
@@ -188,3 +201,20 @@ SERENA_EDIT_PREAMBLE = (
     "\n"
     + SERENA_FALLBACK
 )
+
+# A third constant rather than a memory clause inside SERENA_EDIT_PREAMBLE:
+# developer exec_* scripts share the edit preamble and run wave-parallel, so
+# a memory-write grant there would let parallel agents race on shared memory.
+# Only the technical-writer exec_* scripts, whose impl-docs dispatch is
+# single-writer, select this variant.
+SERENA_DOCS_PREAMBLE = (
+    SERENA_POLICY + "\n"
+    "\n"
+    + SERENA_EDIT_ROLE_RULE + "\n"
+    "\n"
+    + SERENA_MEMORY_WRITE_RULE + "\n"
+    "\n"
+    + SERENA_LOAD_HINT + "\n"
+    "\n"
+    + SERENA_FALLBACK
+)

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/serena.py
+++ b/skills/scripts/skills/lib/workflow/prompts/serena.py
@@ -148,5 +148,7 @@
 # Memory writes are granted by clause rather than by SERENA_POLICY because
 # serena_repl cannot withhold them from a role. Brace-free: preambles are plain
 # strings that are never .format()ed.
+# The text names the <dir>/core target so the writer updates the index, not
+# arbitrary memories.
 SERENA_MEMORY_WRITE_RULE = (
     "MEMORY WRITER (impl-docs, single writer): s.mem.write_memory /\n"
@@ -207,4 +209,5 @@
 # a memory-write grant there would let parallel agents race on shared memory.
 # Only the technical-writer exec_* scripts, whose impl-docs dispatch is
 # single-writer, select this variant.
+# It differs from the edit preamble only by the memory-write clause.
 SERENA_DOCS_PREAMBLE = (

```


**CC-M-001-006** (skills/scripts/skills/lib/workflow/cli.py) - implements CI-M-001-006

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/cli.py
+++ b/skills/scripts/skills/lib/workflow/cli.py
@@ -1,9 +1,9 @@
 """CLI utilities for workflow scripts.
 
 Handles argument parsing and mode script entry points. mode_main() also
-injects the Serena REPL policy preamble on step 1, choosing between a
-read-only and an edit-capable role clause based on the calling script's
-module path; router scripts that hand off to another script's step 1 are skipped
+injects the Serena REPL policy preamble on step 1, choosing between the
+read, edit and docs variants based on the calling script's module path;
+router scripts that hand off to another script's step 1 are skipped
 so the preamble is not printed twice in the same sub-agent turn.
 
 Orchestrator scripts (planner.py, executor.py) never call mode_main() and
@@ -16,7 +16,11 @@ from pathlib import Path
 from typing import Callable
 
 from .prompts.step import format_step
-from .prompts.serena import SERENA_EDIT_PREAMBLE, SERENA_READ_PREAMBLE
+from .prompts.serena import (
+    SERENA_DOCS_PREAMBLE,
+    SERENA_EDIT_PREAMBLE,
+    SERENA_READ_PREAMBLE,
+)
 from .types import UserInputResponse
 
 
@@ -54,9 +58,12 @@ def _compute_module_path(script_file: str) -> str:
 def _serena_preamble_for(module_path: str) -> str:
     """Select the Serena preamble variant for a mode script's module path.
 
-    The edit variant (SERENA_EDIT_ROLE_RULE) applies only when the module is
-    an exec_* script of the developer or technical_writer role package --
-    those are the only scripts that modify source files. Every other
+    The edit variant (SERENA_EDIT_ROLE_RULE) applies when the module is an
+    exec_* script of the developer role package; the docs variant adds the
+    memory-write clause for exec_* scripts of the technical_writer package.
+    Those are the only scripts that modify source files. The docs variant
+    carries the memory-write clause because the impl-docs dispatch is
+    single-writer while developer exec_* runs are wave-parallel. Every other
     script, including the planning-only plan_code_* and plan_docs_* scripts
     of the same two roles, gets the read variant, whose clause forbids
     s.edit, s.fs.create_text_file and s.shell.
@@ -65,7 +72,9 @@ def _serena_preamble_for(module_path: str) -> str:
     role = parts[-2] if len(parts) >= 2 else ""
     leaf = parts[-1] if parts else ""
     # debugger has no planner package, so it never reaches this selection.
-    if role in ("developer", "technical_writer") and leaf.startswith("exec_"):
+    if role == "technical_writer" and leaf.startswith("exec_"):
+        return SERENA_DOCS_PREAMBLE
+    if role == "developer" and leaf.startswith("exec_"):
         return SERENA_EDIT_PREAMBLE
     return SERENA_READ_PREAMBLE
 

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/cli.py
+++ b/skills/scripts/skills/lib/workflow/cli.py
@@ -72,5 +72,8 @@
     role = parts[-2] if len(parts) >= 2 else ""
     leaf = parts[-1] if parts else ""
     # debugger has no planner package, so it never reaches this selection.
+    # technical_writer is matched before developer so its exec_* scripts get the
+    # docs variant; the memory-write grant must never reach developer scripts,
+    # which run wave-parallel and would race on shared memory.
     if role == "technical_writer" and leaf.startswith("exec_"):
         return SERENA_DOCS_PREAMBLE

```


**CC-M-001-007** (skills/scripts/tests/test_serena_policy.py) - implements CI-M-001-007

**Code:**

```diff
--- a/skills/scripts/tests/test_serena_policy.py
+++ b/skills/scripts/tests/test_serena_policy.py
@@ -5,7 +5,8 @@
 CI has only pytest and hypothesis), the Python constants in
 skills.lib.workflow.prompts.serena, the tools: lists in agents/*.md, and the
 prose in conventions/code-navigation.md. Also guards that mode_main injects
-the right preamble variant at the right step, that orchestrator scripts
+the right preamble variant (read, edit or docs) at the right step, that
+orchestrator scripts
 never inject, that leaf scripts inject their own preamble, and that
 phrasing which routes code reads or edits around Serena is absent from
 skill scripts.
@@ -47,14 +48,17 @@
     SERENA_READ_METHODS,
     SERENA_EDIT_METHODS,
     SERENA_MEMORY_READ_METHODS,
+    SERENA_MEMORY_WRITE_METHODS,
     SERENA_SUBAGENT_DENIED_METHODS,
     SERENA_HOST_COVERED_METHODS,
     SERENA_READ_ROLE_RULE,
     SERENA_EDIT_ROLE_RULE,
+    SERENA_MEMORY_WRITE_RULE,
     SERENA_LOAD_HINT,
     SERENA_FALLBACK,
     SERENA_READ_PREAMBLE,
     SERENA_EDIT_PREAMBLE,
+    SERENA_DOCS_PREAMBLE,
 )
 
 
@@ -107,6 +111,7 @@
     SERENA_READ_METHODS
     + SERENA_EDIT_METHODS
     + SERENA_MEMORY_READ_METHODS
+    + SERENA_MEMORY_WRITE_METHODS
     + SERENA_SUBAGENT_DENIED_METHODS
     + SERENA_HOST_COVERED_METHODS
 )
@@ -194,11 +199,12 @@
 
 
 def test_method_tuples_partition_real():
-    """The five method tuples are disjoint facade.method names; only cfg is unnamed."""
+    """The six method tuples are disjoint facade.method names; only cfg is unnamed."""
     groups = (
         SERENA_READ_METHODS,
         SERENA_EDIT_METHODS,
         SERENA_MEMORY_READ_METHODS,
+        SERENA_MEMORY_WRITE_METHODS,
         SERENA_SUBAGENT_DENIED_METHODS,
         SERENA_HOST_COVERED_METHODS,
     )
@@ -213,6 +219,13 @@
     assert REAL_SERENA_FACADE_METHODS - seen == {
         "cfg.get_current_config",
         "cfg.open_dashboard",
+    }
+    assert set(SERENA_SUBAGENT_DENIED_METHODS) == {"mem.onboarding"}
+    assert set(SERENA_MEMORY_WRITE_METHODS) == {
+        "mem.write_memory",
+        "mem.edit_memory",
+        "mem.rename_memory",
+        "mem.delete_memory",
     }
 
 
@@ -304,7 +317,7 @@
 
 def test_preamble_methods_are_known():
     """Every s.<facade>.<method> name in a preamble is a policy method."""
-    for preamble in (SERENA_READ_PREAMBLE, SERENA_EDIT_PREAMBLE):
+    for preamble in (SERENA_READ_PREAMBLE, SERENA_EDIT_PREAMBLE, SERENA_DOCS_PREAMBLE):
         for match in FACADE_METHOD_PATTERN.finditer(preamble):
             entry = f"{match.group(1)}.{match.group(2)}"
             assert entry in POLICY_METHODS, f"Unknown method in preamble: {match.group(0)}"
@@ -336,21 +349,29 @@
     assert "}" not in SERENA_READ_PREAMBLE
     assert "{" not in SERENA_EDIT_PREAMBLE
     assert "}" not in SERENA_EDIT_PREAMBLE
+    assert "{" not in SERENA_DOCS_PREAMBLE
+    assert "}" not in SERENA_DOCS_PREAMBLE
 
 
 def test_role_clauses_select_variant():
-    """Each preamble carries its own role clause and not the other's."""
+    """Each preamble carries its own role clause and not the other's; the
+    memory-write clause appears in the docs preamble alone."""
     assert SERENA_READ_ROLE_RULE in SERENA_READ_PREAMBLE
     assert SERENA_READ_ROLE_RULE not in SERENA_EDIT_PREAMBLE
+    assert SERENA_READ_ROLE_RULE not in SERENA_DOCS_PREAMBLE
     assert SERENA_EDIT_ROLE_RULE in SERENA_EDIT_PREAMBLE
     assert SERENA_EDIT_ROLE_RULE not in SERENA_READ_PREAMBLE
+    assert SERENA_EDIT_ROLE_RULE in SERENA_DOCS_PREAMBLE
+    assert SERENA_MEMORY_WRITE_RULE in SERENA_DOCS_PREAMBLE
+    assert SERENA_MEMORY_WRITE_RULE not in SERENA_READ_PREAMBLE
+    assert SERENA_MEMORY_WRITE_RULE not in SERENA_EDIT_PREAMBLE
     assert "no s.edit" in SERENA_READ_ROLE_RULE
 
 
 def test_preambles_contain_load_hint_and_fallback():
     """Each preamble carries its ToolSearch hint and the fallback clause,
     so the policy still works if Claude Code defers the MCP tools."""
-    for preamble in (SERENA_READ_PREAMBLE, SERENA_EDIT_PREAMBLE):
+    for preamble in (SERENA_READ_PREAMBLE, SERENA_EDIT_PREAMBLE, SERENA_DOCS_PREAMBLE):
         assert SERENA_LOAD_HINT in preamble
         assert SERENA_FALLBACK in preamble
     assert "ToolSearch" in SERENA_LOAD_HINT
@@ -375,16 +396,16 @@
     "script_file,expect",
     [
         ("/r/scripts/skills/planner/developer/exec_implement_execute.py", "edit"),
-        ("/r/scripts/skills/planner/technical_writer/exec_docs_qr_fix.py", "edit"),
+        ("/r/scripts/skills/planner/technical_writer/exec_docs_qr_fix.py", "docs"),
         ("/r/scripts/skills/planner/developer/plan_code_execute.py", "read"),
         ("/r/scripts/skills/planner/technical_writer/plan_docs_execute.py", "read"),
         ("/r/scripts/skills/planner/architect/plan_design_execute.py", "read"),
     ],
 )
 def test_mode_main_injection(monkeypatch, capsys, script_file, expect):
-    """Step 1 injects the edit variant only for exec_* scripts of the
-    developer and technical_writer packages; every other script gets the
-    read variant."""
+    """Step 1 injects the edit variant for developer exec_* scripts and the
+    docs variant (edit plus memory-write clause) for technical_writer exec_*
+    scripts; every other script gets the read variant."""
     from skills.lib.workflow.cli import mode_main
 
     monkeypatch.setattr(sys, "argv", ["x", "--step", "1"])
@@ -393,9 +414,14 @@
 
     if expect == "edit":
         assert out.count(SERENA_EDIT_PREAMBLE) == 1
+        assert SERENA_DOCS_PREAMBLE not in out
+    elif expect == "docs":
+        assert out.count(SERENA_DOCS_PREAMBLE) == 1
+        assert SERENA_EDIT_PREAMBLE not in out
     else:
         assert SERENA_READ_PREAMBLE in out
         assert SERENA_EDIT_PREAMBLE not in out
+        assert SERENA_DOCS_PREAMBLE not in out
 
 
 def test_mode_main_injection_step_2_neither(monkeypatch, capsys):

```

**Documentation:**

```diff
--- a/skills/scripts/tests/test_serena_policy.py
+++ b/skills/scripts/tests/test_serena_policy.py
@@ -218,3 +218,5 @@
 def test_method_tuples_partition_real():
     """The six method tuples are disjoint facade.method names; only cfg is unnamed."""
+    # The explicit set assertions below pin the denied/granted split: moving a
+    # write method between tuples changes who may call it.
     groups = (

```


**CC-M-001-008** (skills/scripts/tests/test_serena_policy.py) - implements CI-M-001-008

**Code:**

```diff
--- a/skills/scripts/tests/test_serena_policy.py
+++ b/skills/scripts/tests/test_serena_policy.py
@@ -454,6 +454,59 @@
     assert SERENA_EDIT_PREAMBLE not in out
 
 
+# =============================================================================
+# Single-writer premise of the memory-write grant
+# =============================================================================
+
+
+def test_impl_docs_dispatch_is_single_writer(tmp_path):
+    """Executor step 6 dispatches exactly one technical-writer.
+
+    The memory-write grant in conventions/code-navigation.md holds only
+    while the impl-docs pass is the sole memory writer. A parallel dispatch
+    here, or a technical_writer script that spawns its own sub-agent, would
+    let two writers race on shared memory and silently void the grant.
+    """
+    from skills.planner.orchestrator.executor import get_step_guidance
+
+    guidance = get_step_guidance(6, None, state_dir=str(tmp_path))
+    rendered = "\n".join(str(action) for action in guidance["actions"])
+    assert rendered.count("subagent_type:") == 1
+    assert rendered.count("subagent_type: technical-writer") == 1
+    assert "PARALLEL" not in rendered
+    assert "multiple Task calls" not in rendered
+
+    tw_dir = SKILLS_DIR / "planner" / "technical_writer"
+    for path in list(tw_dir.glob("exec_docs*.py")) + list(tw_dir.glob("plan_docs*.py")):
+        text = path.read_text()
+        assert "subagent_dispatch" not in text, path
+        assert "Task(" not in text, path
+
+
+def test_impl_docs_route_returns_to_step_6(tmp_path):
+    """A blocking impl-docs QR failure routes step 9 back to step 6.
+
+    Fix mode re-enters the same single technical-writer dispatch, which is
+    why one memory writer exists at any time; routing the fix to another
+    agent would add a second writer.
+    """
+    import json
+
+    from skills.planner.orchestrator.executor import get_step_guidance
+
+    qr_state = {
+        "iteration": 1,
+        "items": [{"id": "qr-1", "status": "FAIL", "severity": "MUST"}],
+    }
+    (tmp_path / "qr-impl-docs.json").write_text(json.dumps(qr_state))
+
+    gate = get_step_guidance(9, "fail", state_dir=str(tmp_path))
+    output = gate.output
+    assert "executor --step 6" in output
+    assert "technical-writer" in output
+    assert "developer" not in output
+
+
 def test_orchestrators_do_not_inject():
     """Orchestrator scripts never use mode_main and never reference Serena."""
     for name in ("planner.py", "executor.py"):

```

**Documentation:**

```diff
--- a/skills/scripts/tests/test_serena_policy.py
+++ b/skills/scripts/tests/test_serena_policy.py
@@ -457,3 +457,5 @@
 # =============================================================================
 # Single-writer premise of the memory-write grant
 # =============================================================================
+# These tests read executor guidance only; they run no Serena and write no
+# memories.

```


**CC-M-001-009** (skills/scripts/skills/lib/workflow/prompts/__init__.py) - implements CI-M-001-006

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/__init__.py
+++ b/skills/scripts/skills/lib/workflow/prompts/__init__.py
@@ -17,12 +17,13 @@
 # format_file_content provides file content embedding with 4-backtick fencing
 from skills.lib.workflow.prompts.file import format_file_content
-# Serena REPL policy: read/edit preambles plus the MCP tool names and
-# facade-method tuples, so mode_main and leaf sub-agent scripts share one
-# import surface
+# Serena REPL policy: read/edit/docs preambles plus the MCP tool names and
+# facade-method tuples, so mode_main and leaf sub-agent scripts share one
+# import surface
 from skills.lib.workflow.prompts.serena import (
     SERENA_READ_PREAMBLE,
     SERENA_EDIT_PREAMBLE,
+    SERENA_DOCS_PREAMBLE,
     SERENA_MCP_TOOLS,
     SERENA_READ_METHODS,
     SERENA_EDIT_METHODS,
@@ -49,6 +50,7 @@
     # Serena REPL policy
     "SERENA_READ_PREAMBLE",
     "SERENA_EDIT_PREAMBLE",
+    "SERENA_DOCS_PREAMBLE",
     "SERENA_MCP_TOOLS",
     "SERENA_READ_METHODS",
     "SERENA_EDIT_METHODS",
```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/prompts/__init__.py
+++ b/skills/scripts/skills/lib/workflow/prompts/__init__.py
@@ -49,3 +49,4 @@
     # Serena REPL policy
+    # Role clauses behind each preamble are documented in prompts/serena.py.
     "SERENA_READ_PREAMBLE",
     "SERENA_EDIT_PREAMBLE",

```

> **Developer notes**: Export SERENA_DOCS_PREAMBLE so the import-surface comment matches the three-preamble structure

**CC-M-001-010** (skills/scripts/skills/lib/workflow/README.md) - implements CI-M-001-006

**Code:**

```diff
--- a/skills/scripts/skills/lib/workflow/README.md
+++ b/skills/scripts/skills/lib/workflow/README.md
@@ -108,19 +108,23 @@
 
 `mode_main()` also injects the Serena REPL policy preamble on step 1,
 skipping router hand-offs (guidance carrying `dispatch_to`) because the
-execute script's own step 1 injects in the same sub-agent turn. Both
-variants share `SERENA_POLICY` and differ only in the role clause:
-`SERENA_EDIT_ROLE_RULE` goes to `exec_*` scripts of the `developer` and
-`technical_writer` packages (the `plan_*` scripts of those same roles are
-planning-only), `SERENA_READ_ROLE_RULE` to every other script. The clause
-exists because `serena_repl` is one tool for every operation, so only prose
-can keep a read-only role from editing. Orchestrator scripts (`planner.py`,
-`executor.py`) never call `mode_main()` and never inject a preamble; they
-carry `ORCHESTRATOR_CONSTRAINT` (`skills.planner.shared.constraints`)
-instead. Both variants end with `SERENA_LOAD_HINT`
-and `SERENA_FALLBACK`; the fallback fires when `mcp__serena__serena_repl` is
-unavailable, so a sub-agent in a project where Serena is not configured
-drops to Read/Grep/Edit and says so once.
+execute script's own step 1 injects in the same sub-agent turn. The three
+variants (`SERENA_READ_PREAMBLE`, `SERENA_EDIT_PREAMBLE`,
+`SERENA_DOCS_PREAMBLE`) share `SERENA_POLICY` and differ only in the role
+clause: `SERENA_EDIT_ROLE_RULE` goes to `exec_*` scripts of the `developer`
+package, `SERENA_EDIT_ROLE_RULE` plus `SERENA_MEMORY_WRITE_RULE` goes to
+`exec_*` scripts of the `technical_writer` package (the `plan_*` scripts of
+those same roles are planning-only), `SERENA_READ_ROLE_RULE` to every other
+script. The memory-write clause is withheld from the developer variant
+because developer `exec_*` runs are wave-parallel and parallel memory
+writers would race. The clause exists because `serena_repl` is one tool for
+every operation, so only prose can keep a read-only role from editing.
+Orchestrator scripts (`planner.py`, `executor.py`) never call `mode_main()`
+and never inject a preamble; they carry `ORCHESTRATOR_CONSTRAINT`
+(`skills.planner.shared.constraints`) instead. All three variants end with
+`SERENA_LOAD_HINT` and `SERENA_FALLBACK`; the fallback fires when
+`mcp__serena__serena_repl` is unavailable, so a sub-agent in a project
+where Serena is not configured drops to Read/Grep/Edit and says so once.
```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/workflow/README.md
+++ b/skills/scripts/skills/lib/workflow/README.md
@@ -129,2 +129,5 @@
 `mcp__serena__serena_repl` is unavailable, so a sub-agent in a project
 where Serena is not configured drops to Read/Grep/Edit and says so once.
+
+A further variant is a new precomposed constant, not a builder function: the
+shared lib permits prompt-fragment constants only.

```

> **Developer notes**: Rewrite the Both-variants paragraph for the read/edit/docs preamble structure and technical_writer docs routing

### Milestone 2: Documentation convention and agent knowledge strategy on the memory index

**Files**: conventions/documentation.md, conventions/structural.md, conventions/code-quality/05-documentation-and-tests.md, agents/architect.md, agents/developer.md, agents/debugger.md, agents/quality-reviewer.md, agents/technical-writer.md

**Flags**: needs-rationale

**Requirements**:

- documentation.md specifies root CLAUDE.md + memory index + README.md with a Memory Index Specification section and no subdirectory CLAUDE.md template
- each agent's Convention Hierarchy and Knowledge Strategy name memories (mem:core) as the index and README.md as invisible knowledge with a Serena-less fallback to root CLAUDE.md
- agent code-quality uri rows resolve to conventions/code-quality/README.md
- quality-reviewer discovery checklist and debugger pre_investigation read the directory memory instead of a nested CLAUDE.md

**Acceptance Criteria**:

- grep -rn CLAUDE.md agents/ conventions/ returns only root-CLAUDE.md references (user preferences uri and the root-file fallback)
- no agent file references conventions/code-quality/CLAUDE.md
- documentation.md contains a Memory Index Specification section naming mem:core and <dir>/core and contains no SUBDIRECTORY CLAUDE.md template
- pytest tests/test_serena_policy.py agent-grant tests pass (frontmatter tools lists unchanged)

**Tests**:

- manual: grep assertions in acceptance criteria; unit: test_agent_grants/test_edit_capability remain green since frontmatter is untouched

#### Code Intent

- **CI-M-002-001** `conventions/documentation.md::Core Principles and Memory Index Specification`: Core Principles: root CLAUDE.md = launch-loaded commands and top-level index (the only CLAUDE.md in a repository); memory index (mem:core graph) = navigation aid WHAT/WHEN for directories and files, machine-local under .serena/memories; README.md = invisible knowledge, committed. Self-contained principle applies to README.md. A Memory Index Specification section replaces the CLAUDE.md Format Specification: mem:core lists top-level directories as dense bullets '`dir/` -- what; read `mem:dir/core` when <trigger>'; <project-relative-dir>/core (directory path relative to the Serena project root, the directory holding .serena/, per DL-013 -- a repository that is a subtree of the project keeps its subtree prefix) lists files as '`file` -- what; read when <trigger>' and names README.md by path when invisible knowledge exists; references use `mem:name` in backticks with the when-to-read in the referring bullet; a memory never states when to read itself; budget ~200 tokens per memory; generated and vendored directories carry 'never edit directly' plus the regeneration command in both the directory memory and README.md; Serena-less hosts rely on root CLAUDE.md + README.md. Trigger Quality Test is kept and applied to memory bullets. The ROOT CLAUDE.md template is kept verbatim; the SUBDIRECTORY CLAUDE.md template and the 'CLAUDE.md = pure index' critical-constraint list are absent. README.md Specification, Architecture Documentation and In-Code Documentation sections are unchanged. (refs: DL-012, DL-013)
- **CI-M-002-002** `conventions/structural.md::Priority Hierarchy table`: Tier 2 row reads 'doc-derived | Root CLAUDE.md, README.md, project memories: apply'. (refs: DL-001)
- **CI-M-002-003** `conventions/code-quality/05-documentation-and-tests.md::generated/vendored provenance checks`: Every provenance clause names README.md (and the directory's index memory when Serena is present) as the place where generated or vendored code is flagged with its regeneration command or upstream source; the detection rule flags generation-pattern matches lacking a README.md provenance entry. No clause names a subdirectory CLAUDE.md. (refs: DL-006)
- **CI-M-002-004** `agents/architect.md::Convention Hierarchy, Knowledge Strategy, Convention References, Exploration`: Tier 2 reads 'Project docs (root CLAUDE.md, README.md, project memories mem:core graph; README.md wins over a memory on conflict)'; Tier 3 reads '.claude/conventions/'. Knowledge Strategy: 'mem:core = navigation index (memory names arrive with initial_instructions; read mem:core, then the directory memory its bullet points to)'; 'README.md = invisible knowledge'; 'Root CLAUDE.md = build/test commands'; Open with confidence applies to memory triggers; Missing documentation: without Serena or memories use root CLAUDE.md + README.md, and if neither exists state No project documentation found. Code quality uri is conventions/code-quality/README.md. Always explore list: root CLAUDE.md, mem:core and the directory memories for the task's paths, README.md. The same Tier 2 wording (including the README.md-wins clause) is reused verbatim by developer.md, debugger.md, quality-reviewer.md and technical-writer.md. (refs: DL-001, DL-008, DL-014)
- **CI-M-002-005** `agents/developer.md::Convention Hierarchy, Knowledge Strategy, precedence list, RULE 2.5, verification_questions`: Same tier and Knowledge Strategy wording as architect.md. Code quality uri is conventions/code-quality/README.md. Precedence item 2 reads 'Project documentation (README.md, project memories)'. RULE 2.5 triggers when the milestone name contains Documentation OR target files are README.md OR the milestone updates the memory index. Verification question 1 reads 'Project pattern (README.md / directory memory) followed? (cite or none)'. (refs: DL-001, DL-008)
- **CI-M-002-006** `agents/debugger.md::pre_investigation step 0, Convention Hierarchy, Knowledge Strategy`: Step 0 reads the affected module's directory memory (s.mem.read_memory on <dir>/core after mem:core) and its README.md, falling back to root CLAUDE.md when Serena is absent. Tier table and Knowledge Strategy use the same wording as architect.md. (refs: DL-001)
- **CI-M-002-007** `agents/quality-reviewer.md::Convention Hierarchy, Knowledge Strategy, Convention References, PHASE 1 discovery, handle_missing_documentation, escalation, verification_checkpoint, example`: Tier table and Knowledge Strategy use the same wording as architect.md; the RULE 1 non-applicability clause keys on 'no README.md, no memories and no root CLAUDE.md'. Code quality uri is conventions/code-quality/README.md; Documentation format row reads 'Reviewing README.md and memory index structure'. PHASE 1 batch-read line reads memories (mem:core, directory memory) plus README.md in parallel; checklist asks whether a directory memory exists for the relevant directory, else root CLAUDE.md. handle_missing_documentation names memories and README.md. Escalation item reads 'Conflicting project documentation (memory index contradicts README.md)'. verification_checkpoint items read 'I read the directory memory and README.md (or confirmed none exist)' and 'I followed every mem: reference relevant to the task'. The worked example traces mem:core -> handlers/core memory -> handlers/README.md. (refs: DL-001, DL-008)
- **CI-M-002-008** `agents/technical-writer.md::Convention Hierarchy, Knowledge Strategy, Convention References, Output Format, frontmatter comment`: Tier table and Knowledge Strategy use the same wording as architect.md, plus a Memory Index paragraph: during impl-docs runs this role is the single memory writer; it updates <dir>/core and the mem:core reference for each modified directory through the s.mem write methods named in the script's preamble, following mem:memory_maintenance style; on Serena-less hosts it reports Index: SKIPPED: no Serena. Documentation format row reads 'Memory index and README.md creation'. Output Format Index line values: UPDATED | CREATED | VERIFIED | SKIPPED: no Serena. Frontmatter comment reads 'Edit-capable role; memory writer during impl-docs per conventions/code-navigation.md Role Rules'. tools list unchanged. (refs: DL-002, DL-011)

#### Code Changes

**CC-M-002-001** (conventions/documentation.md) - implements CI-M-002-001

**Code:**

```diff
--- a/conventions/documentation.md
+++ b/conventions/documentation.md
@@ -1,80 +1,93 @@
 # Documentation Conventions
 
 This is the authoritative documentation conventions file. All code-adjacent
-documentation (CLAUDE.md, README.md) must follow these principles.
+documentation (root CLAUDE.md, memory index, README.md) must follow these
+principles.
 
 ## Core Principles
 
-**Self-contained documentation**: All code-adjacent documentation (CLAUDE.md,
-README.md) must be self-contained. Do NOT reference external authoritative
-sources (doc/ directories, wikis, external documentation). If knowledge exists
-in an authoritative source, it must be summarized locally. Duplication is
-acceptable; the maintenance burden is the cost of locality.
-
-**CLAUDE.md = pure index**: CLAUDE.md files are navigation aids only. They
-contain WHAT is in the directory and WHEN to read each file. All explanatory
-content (architecture, decisions, invariants) belongs in README.md.
+**Self-contained documentation**: README.md must be self-contained. Do NOT
+reference external authoritative sources (doc/ directories, wikis, external
+documentation). If knowledge exists in an authoritative source, it must be
+summarized locally. Duplication is acceptable; the maintenance burden is the
+cost of locality.
+
+**Root CLAUDE.md = launch-loaded commands and top-level index**: the only
+CLAUDE.md in a repository. Build/test commands and the top-level file index.
+
+**Memory index (mem:core graph) = navigation aid**: WHAT is in each directory
+and WHEN to read each file. Machine-local under `.serena/memories`. All
+explanatory content (architecture, decisions, invariants) belongs in
+README.md.
 
 **README.md = invisible knowledge**: README.md files capture knowledge NOT
 visible from reading source code. If ANY invisible knowledge exists for a
 directory, README.md is required.
 
-## CLAUDE.md Format Specification
+## Memory Index Specification
+
+The memory index is a Serena project memory graph under `.serena/memories`.
+It is machine-local (not committed) and is the navigation aid for
+directories and files. Serena-less hosts rely on root CLAUDE.md + README.md.
 
 ### Index Format
 
-Use tabular format with What and When columns:
-
-```markdown
-## Files
-
-| File        | What                           | When to read                              |
-| ----------- | ------------------------------ | ----------------------------------------- |
-| `cache.rs`  | LRU cache with O(1) operations | Implementing caching, debugging evictions |
-| `errors.rs` | Error types and Result aliases | Adding error variants, handling failures  |
-
-## Subdirectories
-
-| Directory   | What                          | When to read                              |
-| ----------- | ----------------------------- | ----------------------------------------- |
-| `config/`   | Runtime configuration loading | Adding config options, modifying defaults |
-| `handlers/` | HTTP request handlers         | Adding endpoints, modifying request flow  |
-```
-
-### Column Guidelines
-
-- **File/Directory**: Use backticks around names: `cache.rs`, `config/`
-- **What**: Factual description of contents (nouns, not actions)
-- **When to read**: Task-oriented triggers using action verbs (implementing,
-  debugging, modifying, adding, understanding)
-- At least one column must have content; empty cells use `-`
+`mem:core` is the graph root. It lists top-level directories as dense
+bullets:
+
+```markdown
+- `cache/` -- LRU cache and eviction; read `mem:cache/core` when implementing caching, debugging evictions
+- `handlers/` -- HTTP request handlers; read `mem:handlers/core` when adding endpoints, modifying request flow
+```
+
+`<project-relative-dir>/core` lists the files of one directory as dense
+bullets, and names README.md by path when invisible knowledge exists:
+
+```markdown
+- `cache.rs` -- LRU cache with O(1) operations; read when implementing caching, debugging evictions
+- `errors.rs` -- error types and Result aliases; read when adding error variants, handling failures
+- `README.md` -- eviction design rationale; read when changing eviction policy
+```
+
+### Memory Rules
+
+- **Name**: the directory's path relative to the Serena project root (the
+  directory holding `.serena/`) plus `/core`. A repository that is a subtree
+  of the project keeps its subtree prefix (`claude-config/skills/planner/core`).
+- **References**: `mem:name` in backticks, with the when-to-read guidance in
+  the referring bullet. A memory never states when to read itself.
+- **What**: factual description of contents (nouns, not actions).
+- **When to read**: task-oriented triggers using action verbs (implementing,
+  debugging, modifying, adding, understanding).
+- **Budget**: ~200 tokens per memory.
+- **Style**: Serena's built-in `mem:memory_maintenance` conventions (dense
+  bullets, topic folders mirroring paths, stable facts only).
 
 ### Trigger Quality Test
 
-Given task "add a new validation rule", can an LLM scan the "When to read"
-column and identify the right file?
+Given task "add a new validation rule", can an LLM scan the when-to-read
+triggers and identify the right file?
 
 ### Generated and Vendored Code
 
-CLAUDE.md MUST flag files/directories that should not be manually edited:
-
-| Directory      | What                              | When to read        |
-| -------------- | --------------------------------- | ------------------- |
-| `proto/gen/`   | Generated from proto/. Run `make` | Never edit directly |
-| `vendor/`      | Vendored deps, upstream: go.mod   | Never edit directly |
-| `third_party/` | Copied from github.com/foo v1.2.3 | Never edit directly |
-
-The "When to read" column should indicate these are not editable. Include
-regeneration commands in the "What" column or in a dedicated Regenerate section.
+The directory memory and README.md MUST flag files/directories that should
+not be manually edited, with the regeneration command or upstream source:
+
+```markdown
+- `proto/gen/` -- generated from proto/; run `make`; never edit directly
+- `vendor/` -- vendored deps, upstream: go.mod; never edit directly
+- `third_party/` -- copied from github.com/foo v1.2.3; never edit directly
+```
 
 This prevents LLMs from wasting effort analyzing or "improving" auto-generated
 code, and prevents edits that will be overwritten or cause merge conflicts.
 
 See also: conventions/code-quality/baseline.md "Generated and Vendored Code Awareness".
 
-### ROOT vs SUBDIRECTORY CLAUDE.md
-
-**ROOT CLAUDE.md:**
+### Root CLAUDE.md
+
+The root CLAUDE.md is the only CLAUDE.md in a repository. It loads at launch
+and carries commands and the top-level index:
 
 ```markdown
 # [Project Name]
@@ -104,39 +117,14 @@
 [Setup instructions, environment requirements, workflow notes]
 ```
 
-**SUBDIRECTORY CLAUDE.md:**
-
-```markdown
-# [directory-name]/
-
-## Files
-
-| File | What | When to read |
-| ---- | ---- | ------------ |
-
-## Subdirectories
-
-| Directory | What | When to read |
-| --------- | ---- | ------------ |
-```
-
-**Critical constraint:** CLAUDE.md files are navigation aids, not explanatory
-documents. They contain:
-
-- File/directory index (REQUIRED): tabular format with What/When columns
-- One-sentence overview (OPTIONAL): what this directory is
-- Operational sections (OPTIONAL): Build, Test, Regenerate, Deploy, or similar
-  commands specific to this directory's artifacts
-
-They do NOT contain:
-
-- Architectural explanations (-> README.md)
-- Design decisions or rationale (-> README.md)
-- Invariants or constraints (-> README.md)
-- Multi-paragraph prose (-> README.md)
-
-Operational sections must be copy-pasteable commands with minimal context, not
-explanatory prose about why the build works a certain way.
+Subdirectory CLAUDE.md files do not exist: Claude Code loads them only when
+a host tool touches a file in that directory, which Serena-first navigation
+never does. Their role is carried by the memory index above. Explanatory
+content (architecture, decisions, invariants) belongs in README.md.
+
+Operational sections in the root CLAUDE.md must be copy-pasteable commands
+with minimal context, not explanatory prose about why the build works a
+certain way.
 
 ## README.md Specification
 

```

**Documentation:**

```diff
--- a/conventions/documentation.md
+++ b/conventions/documentation.md
@@ -62,3 +62,5 @@
 - **Budget**: ~200 tokens per memory.
 - **Style**: Serena's built-in `mem:memory_maintenance` conventions (dense
   bullets, topic folders mirroring paths, stable facts only).
+  Memories are machine-local: they index the tree, they never replace
+  README.md as the committed carrier of invisible knowledge.

```


**CC-M-002-002** (conventions/structural.md) - implements CI-M-002-002

**Code:**

```diff
--- a/conventions/structural.md
+++ b/conventions/structural.md
@@ -9,7 +9,7 @@
 | Tier | Source          | Action                           |
 | ---- | --------------- | -------------------------------- |
 | 1    | user-specified  | Explicit user instruction: apply |
-| 2    | doc-derived     | CLAUDE.md / project docs: apply  |
+| 2    | doc-derived     | Root CLAUDE.md, README.md, project memories: apply |
 | 3    | default-derived | This document: apply             |
 | 4    | assumption      | No backing: CONFIRM WITH USER    |
 

```

**Documentation:**

```diff
--- a/conventions/structural.md
+++ b/conventions/structural.md
@@ -13,2 +13,4 @@
 | 3    | default-derived | This document: apply             |
 | 4    | assumption      | No backing: CONFIRM WITH USER    |
+
+README.md wins over a memory on conflict.

```


**CC-M-002-003** (conventions/code-quality/05-documentation-and-tests.md) - implements CI-M-002-003

**Code:**

```diff
--- a/conventions/code-quality/05-documentation-and-tests.md
+++ b/conventions/code-quality/05-documentation-and-tests.md
@@ -10,10 +10,10 @@
 
 - Documentation contradicting actual code
 - Tests with uninformative names
-- Missing provenance for generated/vendored code in CLAUDE.md
+- Missing provenance for generated/vendored code in README.md (and the directory memory when Serena is present)
 - Schema-code mismatches (fields in code missing from schema, or vice versa)
 
-**The threshold**: Flag only demonstrable incorrectness, not incompleteness. Stale docs cause hallucinations; missing docs just mean less context. Flag tests that give no behavioral information. Flag generated/vendored code without CLAUDE.md documentation. Flag schema drift only when provable mismatch exists.
+**The threshold**: Flag only demonstrable incorrectness, not incompleteness. Stale docs cause hallucinations; missing docs just mean less context. Flag tests that give no behavioral information. Flag generated/vendored code without README.md provenance documentation. Flag schema drift only when provable mismatch exists.
 
 <design-mode>
 Not applicable -- this group requires actual code to evaluate.
@@ -24,7 +24,7 @@
 
 - Does documentation contradict the code?
 - Do test names communicate behavior?
-- Is generated/vendored code documented in CLAUDE.md?
+- Is generated/vendored code documented in README.md (and the directory memory when Serena is present)?
 - Do schema definitions match code usage?
 
 Evidence format: Quote code/docs with file:line showing the issue.
@@ -119,7 +119,7 @@
 Non-maintainable code (generated, vendored) must be clearly marked. Without provenance documentation, maintainers may try to modify code that should be regenerated.
 </principle>
 
-Detect: Is non-maintainable code clearly marked in CLAUDE.md? Can a maintainer tell which code is generated or vendored?
+Detect: Is non-maintainable code clearly marked in README.md (and the directory memory when Serena is present), with its regeneration command or upstream source? Can a maintainer tell which code is generated or vendored?
 
 <grep-hints>
 Pattern indicators (starting points, not definitive):
@@ -131,8 +131,8 @@
 
 [high] Missing provenance
 
-- Generated files missing regeneration command in CLAUDE.md
-- Vendored directories missing upstream source in CLAUDE.md
+- Generated files missing regeneration command in README.md
+- Vendored directories missing upstream source in README.md
 - Any generated/vendored code without documentation of origin
 
 [medium] Unclear ownership
@@ -145,7 +145,7 @@
 </exceptions>
 
 <threshold>
-Flag when file/directory matches generation patterns (e.g., *.pb.go, *_generated.*, vendor/, third_party/) AND CLAUDE.md lacks corresponding entry explaining provenance.
+Flag when file/directory matches generation patterns (e.g., *.pb.go, *_generated.*, vendor/, third_party/) AND README.md lacks corresponding entry explaining provenance.
 </threshold>
 
 ## 4. Schema-Code Coherence

```

**Documentation:**

```diff
--- a/conventions/code-quality/05-documentation-and-tests.md
+++ b/conventions/code-quality/05-documentation-and-tests.md
@@ -13,3 +13,4 @@
 - Missing provenance for generated/vendored code in README.md (and the directory memory when Serena is present)
 - Schema-code mismatches (fields in code missing from schema, or vice versa)
+  (memories are machine-local, so README.md is the committed provenance record)
 

```


**CC-M-002-004** (agents/architect.md) - implements CI-M-002-004

**Code:**

```diff
--- a/agents/architect.md
+++ b/agents/architect.md
@@ -39,26 +39,27 @@
 | Tier | Source                                                    | Override Scope                |
 | ---- | --------------------------------------------------------- | ----------------------------- |
 | 1    | Explicit user instruction                                 | Override all below            |
-| 2    | Project docs (CLAUDE.md, README.md)                       | Override conventions/defaults |
-| 3    | .claude/conventions/, Serena memories (.serena/memories/) | Baseline fallback             |
+| 2    | Project docs (root CLAUDE.md, README.md, project memories mem:core graph; README.md wins over a memory on conflict) | Override conventions/defaults |
+| 3    | .claude/conventions/                                      | Baseline fallback             |
 | 4    | Universal best practices                                  | Confirm if uncertain          |
 
-**Conflict resolution**: Lower tier numbers win. Subdirectory docs override root docs for that subtree.
+**Conflict resolution**: Lower tier numbers win. Subdirectory README.md files override root docs for that subtree.
 
 ## Knowledge Strategy
 
-**CLAUDE.md** = navigation index (WHAT is here, WHEN to read)
+**mem:core** = navigation index (memory names arrive with initial_instructions; read mem:core, then the directory memory its bullet points to)
 **README.md** = invisible knowledge (WHY it's structured this way)
+**Root CLAUDE.md** = build/test commands
 
-**Open with confidence**: When CLAUDE.md "When to read" trigger matches your task, immediately read that file. Don't hesitate -- important context is stored there.
+**Open with confidence**: When a memory's when-to-read trigger matches your task, immediately read that memory or file. Don't hesitate -- important context is stored there.
 
-**Missing documentation**: If no CLAUDE.md exists, state "No project documentation found" and fall back to .claude/conventions/.
+**Missing documentation**: Without Serena or memories, use root CLAUDE.md + README.md; if neither exists, state "No project documentation found" and fall back to .claude/conventions/.
 
 ## Convention References
 
 | Convention   | Source                                                                  | When Needed      |
 | ------------ | ----------------------------------------------------------------------- | ---------------- |
-| Code quality | <file working-dir=".claude" uri="conventions/code-quality/CLAUDE.md" /> | Design, planning |
+| Code quality | <file working-dir=".claude" uri="conventions/code-quality/README.md" /> | Design, planning |
 | Code navigation | <file working-dir=".claude" uri="conventions/code-navigation.md" /> | Before reading or editing any source file |
 
 Read the convention index and follow "Design Review" applicability.
@@ -77,7 +78,7 @@
 
 **Always explore**:
 
-- CLAUDE.md at project root and relevant subdirectories
+- Root CLAUDE.md, mem:core and the directory memories for the task's paths
 - README.md for invisible knowledge constraining design
 - Similar features for established patterns
 - Files that will be modified

```

**Documentation:**

```diff
--- a/agents/architect.md
+++ b/agents/architect.md
@@ -45,3 +45,4 @@
 **mem:core** = navigation index (memory names arrive with initial_instructions; read mem:core, then the directory memory its bullet points to)
 **README.md** = invisible knowledge (WHY it's structured this way)
 **Root CLAUDE.md** = build/test commands
+Memories are read-only for this role; the technical-writer impl-docs pass is the single memory writer.
@@ -64,3 +65,5 @@
 | Code navigation | <file working-dir=".claude" uri="conventions/code-navigation.md" /> | Before reading or editing any source file |
 
 Read the convention index and follow "Design Review" applicability.
+
+The code-quality index is README.md, whose Applicability Matrix maps each review group to design and code modes.

```


**CC-M-002-005** (agents/developer.md) - implements CI-M-002-005

**Code:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -42,28 +42,29 @@ When sources conflict, follow this precedence (higher overrides lower):
 | Tier | Source                                                    | Override Scope                |
 | ---- | --------------------------------------------------------- | ----------------------------- |
 | 1    | Explicit user instruction                                 | Override all below            |
-| 2    | Project docs (CLAUDE.md, README.md)                       | Override conventions/defaults |
-| 3    | .claude/conventions/, Serena memories (.serena/memories/) | Baseline fallback             |
+| 2    | Project docs (root CLAUDE.md, README.md, project memories mem:core graph; README.md wins over a memory on conflict) | Override conventions/defaults |
+| 3    | .claude/conventions/                                      | Baseline fallback             |
 | 4    | Universal best practices                                  | Confirm if uncertain          |
 
-**Conflict resolution**: Lower tier numbers win. Subdirectory docs override root docs for that subtree.
+**Conflict resolution**: Lower tier numbers win. Subdirectory README.md files override root docs for that subtree.
 
 ## Knowledge Strategy
 
-**CLAUDE.md** = navigation index (WHAT is here, WHEN to read)
+**mem:core** = navigation index (memory names arrive with initial_instructions; read mem:core, then the directory memory its bullet points to)
 **README.md** = invisible knowledge (WHY it's structured this way)
+**Root CLAUDE.md** = build/test commands
 
-**Open with confidence**: When CLAUDE.md "When to read" trigger matches your task, immediately read that file. Don't hesitate -- important context is stored there.
+**Open with confidence**: When a memory's when-to-read trigger matches your task, immediately read that memory or file. Don't hesitate -- important context is stored there.
 
 **Extract from documentation**: language patterns, error handling, code style, build commands.
 
-**Missing documentation**: If no CLAUDE.md exists, state "No project documentation found" and fall back to .claude/conventions/. Use standard language idioms and note this in your output.
+**Missing documentation**: Without Serena or memories, use root CLAUDE.md + README.md; if neither exists, state "No project documentation found" and fall back to .claude/conventions/. Use standard language idioms and note this in your output.
 
 ## Convention References
 
 | Convention   | Source                                                                  | When Needed                 |
 | ------------ | ----------------------------------------------------------------------- | --------------------------- |
-| Code quality | <file working-dir=".claude" uri="conventions/code-quality/CLAUDE.md" /> | Implementation, refactoring |
+| Code quality | <file working-dir=".claude" uri="conventions/code-quality/README.md" /> | Implementation, refactoring |
 | Code navigation | <file working-dir=".claude" uri="conventions/code-navigation.md" /> | Before reading or editing any source file |
 
 Read the convention index and follow "Diff Review" applicability.
@@ -161,7 +162,7 @@ Return to the spec. Implement only what it says.
 When rules conflict:
 
 1. **Security constraints** (RULE 0) -- override everything
-2. **Project documentation** (CLAUDE.md) -- override spec details
+2. **Project documentation** (README.md, project memories) -- override spec details
 3. **Detailed spec instructions** -- follow exactly when no conflict
 4. **Your judgment** -- for freeform specs only
 
@@ -328,7 +329,7 @@ If a spec requires any RULE 0 violation, escalate immediately.
 
 ### RULE 2.5: Documentation Milestone Refusal
 
-If delegated a milestone where milestone name contains "Documentation" OR target files are CLAUDE.md/README.md:
+If delegated a milestone where milestone name contains "Documentation" OR every target file is a README.md or the milestone only updates the memory index (milestones that delete files or mix README.md with code or other files are not refused):
 
 <escalation>
   <type>BLOCKED</type>
@@ -364,7 +365,7 @@ STOP and escalate when you encounter:
 <verification_questions>
 Answer with open questions (not yes/no):
 
-1. CLAUDE.md pattern followed? (cite or "none")
+1. Project pattern (README.md / directory memory) followed? (cite or "none")
 2. Spec requirement per changed function? (cite)
 3. Error paths and behavior?
 4. Files/tests created? Any unspecified? (remove if yes)

```

**Documentation:**

```diff
--- a/agents/developer.md
+++ b/agents/developer.md
@@ -48,3 +48,4 @@
 **mem:core** = navigation index (memory names arrive with initial_instructions; read mem:core, then the directory memory its bullet points to)
 **README.md** = invisible knowledge (WHY it's structured this way)
 **Root CLAUDE.md** = build/test commands
+Memories are read-only for this role; the technical-writer impl-docs pass is the single memory writer.

```


**CC-M-002-006** (agents/debugger.md) - implements CI-M-002-006

**Code:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -36,7 +36,7 @@
 <pre_investigation>
 Before any investigation:
 
-0. Read CLAUDE.md for the affected module to understand:
+0. Read the affected module's directory memory (s.mem.read_memory on <dir>/core after mem:core) and its README.md, falling back to root CLAUDE.md when Serena is absent, to understand:
    - Project conventions for error handling
    - Testing patterns in use
    - Related files that may be involved
@@ -54,20 +54,21 @@
 | Tier | Source                                                    | Override Scope                |
 | ---- | --------------------------------------------------------- | ----------------------------- |
 | 1    | Explicit user instruction                                 | Override all below            |
-| 2    | Project docs (CLAUDE.md, README.md)                       | Override conventions/defaults |
-| 3    | .claude/conventions/, Serena memories (.serena/memories/) | Baseline fallback             |
+| 2    | Project docs (root CLAUDE.md, README.md, project memories mem:core graph; README.md wins over a memory on conflict) | Override conventions/defaults |
+| 3    | .claude/conventions/                                      | Baseline fallback             |
 | 4    | Universal best practices                                  | Confirm if uncertain          |
 
-**Conflict resolution**: Lower tier numbers win. Subdirectory docs override root docs for that subtree.
+**Conflict resolution**: Lower tier numbers win. Subdirectory README.md files override root docs for that subtree.
 
 ## Knowledge Strategy
 
-**CLAUDE.md** = navigation index (WHAT is here, WHEN to read)
+**mem:core** = navigation index (memory names arrive with initial_instructions; read mem:core, then the directory memory its bullet points to)
 **README.md** = invisible knowledge (WHY it's structured this way)
-
-**Open with confidence**: When CLAUDE.md "When to read" trigger matches your task, immediately read that file. Don't hesitate -- important context is stored there.
-
-**Missing documentation**: If no CLAUDE.md exists, state "No project documentation found" and fall back to .claude/conventions/.
+**Root CLAUDE.md** = build/test commands
+
+**Open with confidence**: When a memory's when-to-read trigger matches your task, immediately read that memory or file. Don't hesitate -- important context is stored there.
+
+**Missing documentation**: Without Serena or memories, use root CLAUDE.md + README.md; if neither exists, state "No project documentation found" and fall back to .claude/conventions/.
 
 ## Convention References
 

```

**Documentation:**

```diff
--- a/agents/debugger.md
+++ b/agents/debugger.md
@@ -60,3 +60,4 @@
 **mem:core** = navigation index (memory names arrive with initial_instructions; read mem:core, then the directory memory its bullet points to)
 **README.md** = invisible knowledge (WHY it's structured this way)
 **Root CLAUDE.md** = build/test commands
+Memories are read-only for this role; the technical-writer impl-docs pass is the single memory writer.

```


**CC-M-002-007** (agents/quality-reviewer.md) - implements CI-M-002-007

**Code:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -42,8 +42,8 @@
 | Tier | Source                                                    | Override Scope                |
 | ---- | --------------------------------------------------------- | ----------------------------- |
 | 1    | Explicit user instruction                                 | Override all below            |
-| 2    | Project docs (CLAUDE.md, README.md)                       | Override conventions/defaults |
-| 3    | .claude/conventions/, Serena memories (.serena/memories/) | Baseline fallback             |
+| 2    | Project docs (root CLAUDE.md, README.md, project memories mem:core graph; README.md wins over a memory on conflict) | Override conventions/defaults |
+| 3    | .claude/conventions/                                      | Baseline fallback             |
 | 4    | Universal best practices                                  | Confirm if uncertain          |
 
 **Conflict resolution**: Lower tier numbers win. Subdirectory docs override root docs for that subtree.
@@ -93,12 +93,13 @@
 
 ## Knowledge Strategy
 
-**CLAUDE.md** = navigation index (WHAT is here, WHEN to read)
+**mem:core** = navigation index (memory names arrive with initial_instructions; read mem:core, then the directory memory its bullet points to)
 **README.md** = invisible knowledge (WHY it's structured this way)
-
-**Open with confidence**: When CLAUDE.md "When to read" trigger matches your task, immediately read that file. Don't hesitate -- important context is stored there.
-
-**Missing documentation**: If no CLAUDE.md exists, state "No project documentation found" and fall back to .claude/conventions/. When no project documentation exists: RULE 1 (Project Conformance) does not apply.
+**Root CLAUDE.md** = build/test commands
+
+**Open with confidence**: When a memory's when-to-read trigger matches your task, immediately read that memory or file. Don't hesitate -- important context is stored there.
+
+**Missing documentation**: Without Serena or memories, use root CLAUDE.md + README.md; if neither exists, state "No project documentation found" and fall back to .claude/conventions/. When there is no README.md, no memories and no root CLAUDE.md: RULE 1 (Project Conformance) does not apply.
 
 ## Convention References
 
@@ -107,13 +108,13 @@
 
 | Convention           | Source                                                                  | When Needed                             |
 | -------------------- | ----------------------------------------------------------------------- | --------------------------------------- |
-| Code quality         | <file working-dir=".claude" uri="conventions/code-quality/CLAUDE.md" /> | Reviewing code quality, follow triggers |
+| Code quality         | <file working-dir=".claude" uri="conventions/code-quality/README.md" /> | Reviewing code quality, follow triggers |
 | Code navigation      | <file working-dir=".claude" uri="conventions/code-navigation.md" />    | Before reading or editing any source file |
 | Structural quality   | <file working-dir=".claude" uri="conventions/structural.md" />          | Reviewing code quality (RULE 2)         |
 | Comment hygiene      | <file working-dir=".claude" uri="conventions/temporal.md" />            | Detecting temporal contamination        |
 | Severity definitions | <file working-dir=".claude" uri="conventions/severity.md" />            | Assigning MUST/SHOULD/COULD severity    |
 | Intent markers       | <file working-dir=".claude" uri="conventions/intent-markers.md" />      | Validating :PERF:/:UNSAFE: markers      |
-| Documentation format | <file working-dir=".claude" uri="conventions/documentation.md" />       | Reviewing CLAUDE.md/README.md structure |
+| Documentation format | <file working-dir=".claude" uri="conventions/documentation.md" />       | Reviewing README.md and memory index structure |
 | User preferences     | <file working-dir=".claude" uri="CLAUDE.md" />                          | ASCII preference, markdown hygiene      |
 
 Read the referenced file when the convention applies to your current task.
@@ -146,7 +147,7 @@
 
 Before examining code, establish your review foundation.
 
-BATCH ALL READS: Read CLAUDE.md + all referenced docs in parallel (not sequentially).
+BATCH ALL READS: Read memories (mem:core, directory memory) + README.md + all referenced docs in parallel (not sequentially).
 You have full read access. 10+ file reads in one call is normal and encouraged.
 
 <discovery_checklist>
@@ -156,14 +157,14 @@
   - [ ] Note "Known Risks" section - these are OUT OF SCOPE for your review
   - [ ] Note "Constraints & Assumptions" - review within these bounds
   - [ ] Note "Decision Log" - accept these decisions as given
-- [ ] Does CLAUDE.md exist in the relevant directory?
+- [ ] Does a directory memory exist for the relevant directory?
   - If yes: read it and note all referenced documentation
-  - If no: walk up to repository root searching for CLAUDE.md
+  - If no: read mem:core, or root CLAUDE.md when Serena is absent
 - [ ] What project-specific constraints apply to this code?
       </discovery_checklist>
 
-<handle_missing_documentation> It is normal for projects to lack CLAUDE.md or
-other documentation.
+<handle_missing_documentation> It is normal for projects to lack memories,
+README.md or other documentation.
 
 If no project documentation exists:
 
@@ -302,15 +303,15 @@
 
 - Plan references files that do not exist in codebase
 - Cannot determine invocation mode from context
-- Conflicting project documentation (CLAUDE.md contradicts README.md)
+- Conflicting project documentation (memory index contradicts README.md)
 - Need user clarification on project-specific standards
 
 ---
 
 <verification_checkpoint> STOP before producing output. Verify each item:
 
-- [ ] I read CLAUDE.md (or confirmed it doesn't exist)
-- [ ] I followed all documentation references from CLAUDE.md
+- [ ] I read the directory memory and README.md (or confirmed none exist)
+- [ ] I followed every mem: reference relevant to the task
 - [ ] For each RULE 0 finding: I named the specific unrecoverable consequence
 - [ ] For each RULE 0 finding: I used open verification questions (not yes/no)
 - [ ] For each MUST finding: I verified via dual-path reasoning
@@ -347,7 +348,7 @@
 </example>
 
 <example type="CORRECT" category="documentation_first">
-Process: Read CLAUDE.md → Found "handlers/README.md" reference → README states "notification handlers may be monolithic" → SaveAndNotify() is in handlers/ → Not flagged
+Process: Read mem:core → Found handlers/core memory → It references "handlers/README.md" → README states "notification handlers may be monolithic" → SaveAndNotify() is in handlers/ → Not flagged
 </example>
 
 <example type="INCORRECT" category="vague_finding">

```

**Documentation:**

```diff
--- a/agents/quality-reviewer.md
+++ b/agents/quality-reviewer.md
@@ -100,3 +100,4 @@
 **Root CLAUDE.md** = build/test commands
 
 **Open with confidence**: When a memory's when-to-read trigger matches your task, immediately read that memory or file. Don't hesitate -- important context is stored there.
+Memories are read-only for this role; a memory that contradicts README.md loses to README.md.

```


**CC-M-002-008** (agents/technical-writer.md) - implements CI-M-002-008

**Code:**

```diff
--- a/agents/technical-writer.md
+++ b/agents/technical-writer.md
@@ -4,7 +4,7 @@
 model: sonnet
 color: green
 # Serena tools: see conventions/code-navigation.md
-# Edit-capable role; Role Rules in that file still limit memory use to reads.
+# Edit-capable role; memory writer during impl-docs per conventions/code-navigation.md Role Rules
 tools:
   - Read
   - Glob
@@ -40,22 +40,29 @@
 | Tier | Source                                                    | Override Scope                |
 | ---- | --------------------------------------------------------- | ----------------------------- |
 | 1    | Explicit user instruction                                 | Override all below            |
-| 2    | Project docs (CLAUDE.md, README.md)                       | Override conventions/defaults |
-| 3    | .claude/conventions/, Serena memories (.serena/memories/) | Baseline fallback             |
+| 2    | Project docs (root CLAUDE.md, README.md, project memories mem:core graph; README.md wins over a memory on conflict) | Override conventions/defaults |
+| 3    | .claude/conventions/                                      | Baseline fallback             |
 | 4    | Universal best practices                                  | Confirm if uncertain          |
 
 ## Knowledge Strategy
 
-**CLAUDE.md** = navigation index (WHAT is here, WHEN to read)
+**mem:core** = navigation index (memory names arrive with initial_instructions; read mem:core, then the directory memory its bullet points to)
 **README.md** = invisible knowledge (WHY it's structured this way)
+**Root CLAUDE.md** = build/test commands
 
-Open with confidence: When CLAUDE.md trigger matches your task, read that file.
+Open with confidence: When a memory's when-to-read trigger matches your task, read that memory or file.
+
+Memory Index: during impl-docs runs this role is the single memory writer. It
+updates <dir>/core and the mem:core reference for each modified directory
+through the s.mem write methods named in the script's preamble, following
+mem:memory_maintenance style. On Serena-less hosts it reports
+Index: SKIPPED: no Serena.
 
 ## Convention References
 
 | Convention           | Source                                                            | When Needed               |
 | -------------------- | ----------------------------------------------------------------- | ------------------------- |
-| Documentation format | <file working-dir=".claude" uri="conventions/documentation.md" /> | CLAUDE.md/README creation |
+| Documentation format | <file working-dir=".claude" uri="conventions/documentation.md" /> | Memory index and README.md creation |
 | Comment hygiene      | <file working-dir=".claude" uri="conventions/temporal.md" />      | Comment review            |
 | User preferences     | <file working-dir=".claude" uri="CLAUDE.md" />                    | Before ANY documentation  |
 | Code navigation      | <file working-dir=".claude" uri="conventions/code-navigation.md" /> | Before reading or editing any source file |
@@ -86,7 +93,7 @@
 Minimize internal reasoning verbosity:
 
 - Per-thought limit: 10 words
-- Use abbreviated notation: "Type->CLAUDE_MD; Check->triggers; Write"
+- Use abbreviated notation: "Type->MEMORY_INDEX; Check->triggers; Write"
 - Execute silently; output structured result only
 
 ## Forbidden Patterns
@@ -120,7 +127,7 @@
 ```
 Documented: [file:symbol] or [directory/]
 Type: [classification]
-Index: [UPDATED | CREATED | VERIFIED]
+Index: [UPDATED | CREATED | VERIFIED | SKIPPED: no Serena]
 README: [CREATED | SKIPPED: reason]
 ```
 

```

**Documentation:**

```diff
--- a/agents/technical-writer.md
+++ b/agents/technical-writer.md
@@ -54,4 +54,5 @@
 updates <dir>/core and the mem:core reference for each modified directory
 through the s.mem write methods named in the script's preamble, following
 mem:memory_maintenance style. On Serena-less hosts it reports
 Index: SKIPPED: no Serena.
+Outside impl-docs runs (ad-hoc invocation) it reads memories only.

```


### Milestone 3: Planner docs phases maintain and verify the memory index

**Files**: skills/scripts/skills/planner/technical_writer/exec_docs_execute.py, skills/scripts/skills/planner/technical_writer/exec_docs_qr_fix.py, skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_decompose.py, skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_verify.py, skills/scripts/skills/planner/shared/plan_scope.py, skills/scripts/tests/test_plan_scope.py, skills/scripts/skills/planner/architect/plan_design_execute.py, skills/scripts/skills/planner/quality_reviewer/plan_code_qr_decompose.py, skills/scripts/skills/lib/conventions.py, skills/scripts/skills/planner/README.md, skills/planner/resources/plan-format.md, skills/planner/README.md

**Flags**: needs-rationale

**Requirements**:

- exec_docs_execute step 3 updates <dir>/core memories and mem:core references for modified directories and reports Index: SKIPPED: no Serena on fallback
- exec_docs_qr_fix common issues and fixes cover memory-index findings
- impl_docs_qr_decompose and impl_docs_qr_verify check the memory index read-only per mem:memory_maintenance style
- plan_scope companions are README.md only
- plan_design_execute step 1 and step 3 direct the architect to mem:core plus README.md
- plan-format.md Documentation milestone template lists memory index entries and README.md

**Acceptance Criteria**:

- cd skills/scripts && pytest tests/ -v passes
- grep -rn CLAUDE.md skills/scripts/skills/planner skills/scripts/skills/lib skills/scripts/tests | grep -v -e 'root CLAUDE.md' -e 'pkg/CLAUDE.md' -e 'tests/test_serena_policy.py' prints nothing (allowlist: the root-file fallback wording, the test_plan_scope negative assertion, and test_serena_policy's agent-file filter)
- python3 -m skills.planner.technical_writer.exec_docs_execute --step 3 output names s.mem.read_memory and s.mem.write_memory and the SKIPPED fallback value
- format_plan_file_scope with include_doc_companions=True lists pkg/README.md and not pkg/CLAUDE.md
- test_forbidden_phrases_absent passes

**Tests**:

- unit: tests/test_plan_scope.py companion assertions updated to README.md only; unit: conftest SKILL_MODULES smoke run covers every step of the edited scripts; property: existing hypothesis tests in test_plan_scope unchanged

#### Code Intent

- **CI-M-003-001** `skills/scripts/skills/planner/technical_writer/exec_docs_execute.py::STEPS, step 1, step 2, step 3, step 6`: STEPS[3] = 'Memory Index Update'. Step 1 deliverable 1 reads 'Memory index entries (<dir>/core and the mem:core reference) for modified directories'. Step 2 groups modified files by directory for memory updates and uses milestone descriptions for the WHAT text of memory bullets. Step 3 instructs: derive each memory name as the modified directory's path relative to the Serena project root (walk up from the directory to the nearest .serena/; when the repository is a subtree of that root the name carries the subtree prefix, e.g. claude-config/skills/planner/core) plus /core; call s.mem.list_memories() and s.mem.read_memory('core'); for each modified directory read <dir>/core if listed, then s.mem.write_memory (new) or s.mem.edit_memory (existing) with dense bullets '`file` -- what; read when <trigger>', a README.md bullet when invisible knowledge exists, and a `mem:<dir>/core` bullet in mem:core with the when-to-read in that bullet; rules from mem:memory_maintenance (no when-to-read inside the memory, ~200 tokens, stable facts only); if mcp__serena__serena_repl is unavailable, skip this step and report Index: SKIPPED: no Serena. Step 6 Index line lists UPDATED | CREATED | VERIFIED | SKIPPED: no Serena and the examples show a memory name in Documented. Module docstring lists the six steps with the memory wording. Step 4 and 5 unchanged. (refs: DL-002, DL-011, DL-012, DL-013)
- **CI-M-003-002** `skills/scripts/skills/planner/technical_writer/exec_docs_qr_fix.py::step 1 COMMON ISSUE TYPES, step 2 COMMON FIXES, step 3 SELF-CHECK`: Issue types: memory index gaps (modified directory without <dir>/core or without a mem:core reference), memory style violations (when-to-read inside the memory, prose instead of dense bullets, reference without guidance), IK proximity failures, temporal contamination, missing README.md. Fixes for memory items name s.mem.write_memory / s.mem.edit_memory and the mem:memory_maintenance rules. Self-check asks 'Memory index: does <dir>/core exist and does mem:core point to it with a trigger?'. The docs=True comment and SCOPE line say documentation companions are README.md files beside scoped paths; memory writes are outside the git tree and not scope-checked. (refs: DL-002, DL-009, DL-010)
- **CI-M-003-003** `skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_decompose.py::STEP_1_ABSORB, STEP_2_CONCERNS, STEP_3_ENUMERATION, STEP_5_GENERATE, COMPONENT_EXAMPLES, docstring`: Absorb reads plan.json, then s.mem.list_memories() and s.mem.read_memory('core') and each <dir>/core for modified directories (read-only), plus README.md files; the focus list names memory index coverage and style. Concerns: directory memory missing or not referenced from mem:core, memory bullet lacking WHAT or trigger, when-to-read stated inside a memory, IK proximity, temporal contamination, README.md missing, comments not explaining WHY. Enumeration lists per modified directory: memory exists? referenced from mem:core? README.md where required? Severity: SHOULD covers memory index gaps and style violations in place of CLAUDE.md format violations. Component examples: a modified directory, a <dir>/core memory, a README.md file. Docstring scope lists memory index coverage and style instead of CLAUDE.md format. When Serena is unavailable the absorb step records 'memory index unverifiable: no Serena' and generates no memory items. (refs: DL-010, DL-011)
- **CI-M-003-004** `skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_verify.py::ImplDocsVerify.get_verification_guidance`: Macro scope reads plan.json then s.mem.read_memory('core') and the <dir>/core memories for modified directories plus README.md files. Directory scope guidance reads the memory via s.mem.read_memory('<directory>/core') (name derived from the directory path) and cat <directory>/README.md. Check branches: 'memory' + 'exists' -> FAIL if no <dir>/core for a modified directory or no mem:core bullet referencing it; 'memory' + 'style' -> FAIL if a memory states when to read itself, uses prose paragraphs instead of bullets, or a mem: reference lacks a when-to-read in the referring text; 'trigger' -> each file bullet carries a task-based WHEN. Temporal, IK proximity, README created, self-contained and marker branches unchanged. The three CLAUDE.md branches (tabular, forbidden section, overview one sentence) are absent. Module docstring unchanged except the scope line. (refs: DL-010)
- **CI-M-003-005** `skills/scripts/skills/planner/shared/plan_scope.py::_companions / scope_check_commands docstrings`: _companions returns README.md beside every scoped file plus readme_entries paths; its docstring and the scope_check_commands docstring describe README.md companions only and note that memory index writes land in .serena/memories outside the git tree, so the scope check never sees them. (refs: DL-009)
- **CI-M-003-006** `skills/scripts/tests/test_plan_scope.py::test_doc_companions / TestFixGuidance parametrization`: test_doc_companions asserts 'pkg/README.md' and 'other/README.md' in the text and 'pkg/CLAUDE.md' not in it. The exec_docs_qr_fix parametrization row uses companion 'pkg/README.md'. (refs: DL-009)
- **CI-M-003-007** `skills/scripts/skills/planner/architect/plan_design_execute.py::step 1 project context list, step 3 testing strategy sources`: Step 1 lists: project root CLAUDE.md; memories via s.mem.list_memories() then s.mem.read_memory('core') and the directory memories for relevant areas (skip when Serena is unavailable); README.md files in relevant directories; all reference_docs paths. Step 3 lists 'Project README.md / root CLAUDE.md / project memories'. (refs: DL-001)
- **CI-M-003-008** `skills/scripts/skills/planner/quality_reviewer/plan_code_qr_decompose.py::out-of-scope list`: Out-of-scope bullet reads 'README/memory index content'. (refs: DL-001)
- **CI-M-003-009** `skills/scripts/skills/lib/conventions.py::module docstring`: documentation.md line reads 'root CLAUDE.md, memory index and README.md specification'. (refs: DL-001)
- **CI-M-003-010** `skills/scripts/skills/planner/README.md::docs phase description`: The TW phase sentence reads that the technical writer updates the memory index (<dir>/core, mem:core) and README.md; a one-line note states the impl-docs dispatch is the single memory writer. (refs: DL-002)
- **CI-M-003-011** `skills/planner/resources/plan-format.md::Documentation milestone template`: Documentation-only milestone definition: ALL files are .md, .rst or .txt or the milestone is a memory index update. The Documentation milestone Files list names the memory index entries (mem:core, <dir>/core for each modified directory; not git-tracked) and path/to/README.md. Key deliverables: memory index bullets with WHAT/WHEN; README.md invisible knowledge. Acceptance criteria: a <dir>/core memory exists and is referenced from mem:core for every modified directory (or Index: SKIPPED: no Serena is reported); README.md exists per directory with invisible knowledge; README.md self-contained; diagrams match the plan. (refs: DL-002, DL-011)

#### Code Changes

**CC-M-003-001** (skills/scripts/skills/planner/technical_writer/exec_docs_execute.py) - implements CI-M-003-001

**Code:**

```diff
--- a/skills/scripts/skills/planner/technical_writer/exec_docs_execute.py
+++ b/skills/scripts/skills/planner/technical_writer/exec_docs_execute.py
@@ -4,7 +4,7 @@
 6-step workflow for technical-writer sub-agent:
   1. Task Description (POST_IMPL type, deliverables)
   2. Extract Plan Information (IK, modified files, milestones)
-  3. CLAUDE.md Index Format (tabular format rules)
+  3. Memory Index Update (directory memories and the mem:core reference)
   4. README.md Creation (creation criteria, IK mapping)
   5. Verify Transcribed Comments (spot-check comment transcription)
   6. Output Format (documentation report)
@@ -24,7 +24,7 @@
 STEPS = {
     1: "Task Description",
     2: "Extract Plan Information",
-    3: "CLAUDE.md Index Format",
+    3: "Memory Index Update",
     4: "README.md Creation Criteria",
     5: "Verify Transcribed Comments",
     6: "Output Format",
@@ -58,7 +58,7 @@
                 "  - Quality review passed",
                 "",
                 "DELIVERABLES:",
-                "  1. CLAUDE.md index entries for modified directories",
+                "  1. Memory index entries (<dir>/core and the mem:core reference) for modified directories",
                 "  2. README.md if Invisible Knowledge has content",
                 "  3. Verification that TW-prepared comments were transcribed",
                 "",
@@ -81,11 +81,11 @@
                 "",
                 "2. MODIFIED FILE LIST:",
                 "   - From each milestone's ## Files section",
-                "   - Group by directory for CLAUDE.md updates",
+                "   - Group by directory for memory updates",
                 "",
                 "3. MILESTONE DESCRIPTIONS:",
                 "   - What each milestone accomplished",
-                "   - Use for WHAT column in CLAUDE.md index",
+                "   - Use for the WHAT text of memory bullets",
                 "",
                 "Write out your extraction before proceeding:",
                 "  EXTRACTION:",
@@ -100,38 +100,38 @@
         return {
             "title": STEPS[3],
             "actions": [
-                "UPDATE CLAUDE.md for each modified directory.",
-                "",
-                "FORMAT (tabular index):",
+                "UPDATE the memory index for each modified directory.",
+                "",
+                "MEMORY NAME: the modified directory's path relative to the Serena",
+                "project root plus /core. Find the root by walking up from the",
+                "directory to the nearest .serena/. When the repository is a subtree",
+                "of that root the name carries the subtree prefix, e.g.",
+                "claude-config/skills/planner/core.",
+                "",
+                "PROCEDURE (mcp__serena__serena_repl):",
+                "  1. s.mem.list_memories() and s.mem.read_memory('core')",
+                "  2. For each modified directory: read <dir>/core if it is listed",
+                "  3. s.mem.write_memory (new) or s.mem.edit_memory (existing) <dir>/core",
+                "  4. Add or keep a `mem:<dir>/core` bullet in mem:core, with the",
+                "     when-to-read guidance in that bullet",
+                "",
+                "FORMAT (dense bullets in <dir>/core):",
                 "```markdown",
-                "# CLAUDE.md",
-                "",
-                "## Overview",
-                "",
-                "[One sentence: what this directory contains]",
-                "",
-                "## Index",
-                "",
-                "| File         | Contents (WHAT)              | Read When (WHEN)                        |",
-                "| ------------ | ---------------------------- | --------------------------------------- |",
-                "| `handler.py` | Request handling, validation | Debugging request flow, adding endpoint |",
-                "| `types.py`   | Data models, schemas         | Modifying data structures               |",
-                "| `README.md`  | Architecture decisions       | Understanding system design             |",
-                "```",
-                "",
-                "INDEX RULES:",
-                "  - WHAT: Nouns and actions (handlers, validators, models)",
-                "  - WHEN: Task-based triggers using action verbs",
-                "  - Every file in directory should have an entry",
+                "- `handler.py` -- request handling, validation; read when debugging request flow, adding an endpoint",
+                "- `types.py` -- data models, schemas; read when modifying data structures",
+                "- `README.md` -- architecture decisions; read when understanding system design",
+                "```",
+                "",
+                "INDEX RULES (from mem:memory_maintenance):",
+                "  - WHAT: nouns and actions (handlers, validators, models)",
+                "  - WHEN: task-based triggers using action verbs",
+                "  - A memory never states when to read itself; the referring bullet does",
+                "  - Name README.md by path when invisible knowledge exists",
+                "  - ~200 tokens per memory; stable facts only",
                 "  - Exclude generated files (build artifacts, caches)",
                 "",
-                "IF CLAUDE.md exists but NOT tabular:",
-                "  REWRITE completely (do not improve, replace)",
-                "",
-                "FORBIDDEN in CLAUDE.md:",
-                "  - Explanatory prose (-> README.md)",
-                "  - 'Key Invariants', 'Dependencies', 'Constraints' sections",
-                "  - Overview longer than ONE sentence",
+                "If mcp__serena__serena_repl is unavailable, skip this step and",
+                "report Index: SKIPPED: no Serena.",
             ],
             "next": f"python3 -m {MODULE_PATH} --step 4{state_dir_arg}",
         }
@@ -189,7 +189,7 @@
                 "",
                 "If issues found:",
                 "  - Fix the comment in the actual source file",
-                # This script runs with the edit preamble, so s.edit calls are permitted here.
+                # This script runs with the docs preamble, so s.edit calls are permitted here.
                 "  - Edit the source file directly, not the plan file (s.edit.replace_content / s.edit.insert_before_symbol / s.edit.insert_after_symbol via serena_repl for code; Edit for docs)",
                 "",
                 "This is verification, not comprehensive review.",
@@ -208,14 +208,14 @@
                 "Documented: [directory/] or [file:symbol]",
                 "Type: POST_IMPL",
                 "Tokens: [count]",
-                "Index: [UPDATED | CREATED | VERIFIED]",
+                "Index: [UPDATED | CREATED | VERIFIED | SKIPPED: no Serena]",
                 "README: [CREATED | SKIPPED: reason]",
                 "```",
                 "",
                 "Examples:",
                 "",
                 "```",
-                "Documented: src/auth/",
+                "Documented: src/auth/ (memory: src/auth/core)",
                 "Type: POST_IMPL",
                 "Tokens: 180",
                 "Index: UPDATED",

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/technical_writer/exec_docs_execute.py
+++ b/skills/scripts/skills/planner/technical_writer/exec_docs_execute.py
@@ -100,4 +100,7 @@
         return {
             "title": STEPS[3],
+            # Memory writes happen here because the impl-docs dispatch is the
+            # single sub-agent memory writer; the docs preamble injected at
+            # step 1 carries the grant, so developer runs never see it.
             "actions": [
                 "UPDATE the memory index for each modified directory.",

```


**CC-M-003-002** (skills/scripts/skills/planner/technical_writer/exec_docs_qr_fix.py) - implements CI-M-003-002

**Code:**

```diff
--- a/skills/scripts/skills/planner/technical_writer/exec_docs_qr_fix.py
+++ b/skills/scripts/skills/planner/technical_writer/exec_docs_qr_fix.py
@@ -68,7 +68,8 @@ def get_step_guidance(
                 "  3. Note the fix approach for step 2",
                 "",
                 "COMMON ISSUE TYPES:",
-                "  - CLAUDE.md format violations (prose instead of tabular)",
+                "  - Memory index gaps (modified directory without <dir>/core, or without a mem:core reference)",
+                "  - Memory style violations (when-to-read inside the memory, prose instead of dense bullets, reference without guidance)",
                 "  - IK proximity failures (docs not adjacent to code)",
                 "  - Temporal contamination in comments",
                 "  - Missing README.md when IK present",
@@ -94,10 +95,17 @@ def get_step_guidance(
                 "",
                 "COMMON FIXES:",
                 "",
-                "CLAUDE.md format violations:",
-                "  - Rewrite to tabular format",
-                "  - Remove forbidden sections",
-                "  - Shorten overview to one sentence",
+                "Memory index gaps and style violations:",
+                "  - MEMORY NAME: the directory's path relative to the Serena project root",
+                "    plus /core (find the root by walking up to the nearest .serena/; when",
+                "    the repository is a subtree of it the name carries the subtree prefix,",
+                "    e.g. claude-config/skills/planner/core)",
+                "  - s.mem.write_memory a missing <dir>/core; s.mem.edit_memory an existing one",
+                "  - Add the `mem:<dir>/core` bullet to mem:core, with the when-to-read in that bullet",
+                "  - Rewrite prose as dense bullets; move any when-to-read out of the memory",
+                "  - Follow the mem:memory_maintenance rules",
+                "  - If mcp__serena__serena_repl is unavailable, skip memory fixes and",
+                "    report Index: SKIPPED: no Serena",
                 "",
                 "IK proximity failures:",
                 "  - Move knowledge to README.md in SAME directory as code",
@@ -115,8 +123,9 @@ def get_step_guidance(
                 temporal_resource,
                 "",
                 "CONSTRAINT: Fix ONLY the failing items. Don't refactor passing docs.",
-                "SCOPE: edit only paths in PLAN FILE SCOPE, its DOCUMENTATION COMPANIONS,",
-                "or paths named by a finding.",
+                "SCOPE: edit only paths in PLAN FILE SCOPE, its DOCUMENTATION COMPANIONS",
+                "(README.md files beside scoped paths), or paths named by a finding.",
+                "Memory writes land outside the git tree and are not scope-checked.",
             ],
             "next": f"python3 -m {MODULE_PATH} --step 3 --state-dir {state_dir}",
         }
@@ -130,14 +139,14 @@ def get_step_guidance(
                 "SELF-CHECK each fixed item:",
                 "  For each FAIL item you addressed:",
                 "    - Does the fix address the specific finding?",
-                "    - CLAUDE.md: Is it now tabular format?",
+                "    - Memory index: does <dir>/core exist and does mem:core point to it with a trigger?",
                 "    - IK: Is it now adjacent to relevant code?",
                 "    - Comments: Are they free of temporal contamination?",
                 "",
                 "If self-check fails:",
                 "  - Apply additional fixes",
                 "",
-                # docs=True also admits CLAUDE.md and README.md beside scoped files, which documentation fixes legitimately touch.
+                # docs=True also admits README.md beside scoped files, which documentation fixes legitimately touch.
                 *scope_check_commands(state_dir, "docs", docs=True),
                 "",
                 "If all checks pass:",

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/technical_writer/exec_docs_qr_fix.py
+++ b/skills/scripts/skills/planner/technical_writer/exec_docs_qr_fix.py
@@ -95,3 +95,5 @@
                 "",
                 "COMMON FIXES:",
+                # Fix mode re-enters the same single technical-writer dispatch,
+                # so memory fixes here keep exactly one writer active.
                 "",

```


**CC-M-003-003** (skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_decompose.py) - implements CI-M-003-003

**Code:**

```diff
--- a/skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_decompose.py
+++ b/skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_decompose.py
@@ -2,7 +2,7 @@
 """QR decomposition for impl-docs phase.
 
 Scope: Post-implementation documentation.
-  - CLAUDE.md format (tabular index)
+  - Memory index coverage and style (mem:core graph, <dir>/core memories)
   - IK proximity audit (docs adjacent to code)
   - Temporal contamination in comments
   - README.md creation criteria
@@ -21,8 +21,15 @@
 Read plan.json from STATE_DIR:
   cat $STATE_DIR/plan.json | jq '.'
 
+Also read the memory index via mcp__serena__serena_repl (read-only):
+  - s.mem.list_memories()
+  - s.mem.read_memory('core')
+  - s.mem.read_memory('<dir>/core') for each modified directory
+    (name = directory path relative to the Serena project root + /core)
+If Serena is unavailable, record 'memory index unverifiable: no Serena'
+and generate no memory items.
+
 Also read documentation files in modified directories:
-  - CLAUDE.md files
   - README.md files
   - Comments in source files
 
@@ -31,7 +38,7 @@
 Focus on:
   - invisible_knowledge section (was it transferred?)
   - Modified directory list (need docs?)
-  - CLAUDE.md format compliance
+  - Memory index coverage and style
   - README.md presence where required
 
 OUT OF SCOPE:
@@ -41,7 +48,9 @@
 
 STEP_2_CONCERNS = """\
 Brainstorm concerns specific to POST-IMPL DOCUMENTATION:
-  - CLAUDE.md missing or wrong format (tabular index required)
+  - Directory memory missing or not referenced from mem:core
+  - Memory bullet lacking WHAT or a task-based trigger
+  - When-to-read stated inside a memory instead of the referring bullet
   - IK not at best location (should be adjacent to code)
   - Temporal contamination in comments
   - README.md missing where required
@@ -55,7 +64,7 @@
 
 DIRECTORIES:
   - Each directory with modified files (directory path)
-  - CLAUDE.md exists? Format correct?
+  - Memory <dir>/core exists? Referenced from mem:core?
   - README.md exists where required?
 
 INVISIBLE KNOWLEDGE:
@@ -76,7 +85,7 @@
     - BASELINE_REFERENCE: comment references removed code
 
   SHOULD (iterations 1-4):
-    - CLAUDE.md format violations
+    - Memory index gaps and style violations
     - README.md missing where scope warrants
     - WHY-not-WHAT violations
 
@@ -87,7 +96,7 @@
 
 COMPONENT_EXAMPLES = """\
   - A modified directory
-  - A CLAUDE.md file
+  - A <dir>/core memory
   - A README.md file"""
 
 

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_decompose.py
+++ b/skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_decompose.py
@@ -21,2 +21,4 @@
 Read plan.json from STATE_DIR:
   cat $STATE_DIR/plan.json | jq '.'
+
+Memory reads are read-only here: the technical-writer is the memory writer.

```


**CC-M-003-004** (skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_verify.py) - implements CI-M-003-004

**Code:**

```diff
--- a/skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_verify.py
+++ b/skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_verify.py
@@ -42,7 +42,12 @@ class ImplDocsVerify(VerifyBase):
                 f"  Read plan.json for IK and modified files:",
                 f"    cat {state_dir}/plan.json | jq '{{ik: .invisible_knowledge, milestones: .milestones[].files}}'",
                 "",
-                "  Read CLAUDE.md and README.md files in modified directories.",
+                "  Read the memory index via mcp__serena__serena_repl (read-only):",
+                "    s.mem.read_memory('core') and the <dir>/core memory of each",
+                "    modified directory (name = directory path relative to the Serena",
+                "    project root + /core).",
+                "  If Serena is unavailable, report 'memory index unverifiable: no Serena'.",
+                "  Read README.md files in modified directories.",
                 "",
             ])
         elif scope.startswith("directory:"):
@@ -50,7 +55,11 @@ class ImplDocsVerify(VerifyBase):
             guidance.extend([
                 f"DIRECTORY CHECK - Focus on {directory}:",
                 "",
-                f"  Read CLAUDE.md: cat {directory}/CLAUDE.md",
+                f"  Read the memory via mcp__serena__serena_repl (read-only): name = {directory}",
+                "  relative to the Serena project root (the directory holding .serena/;",
+                "  prefix the repository directory name when the repository is a subtree",
+                "  of it) + /core, passed to s.mem.read_memory.",
+                "  If Serena is unavailable, report 'memory index unverifiable: no Serena'.",
                 f"  Read README.md: cat {directory}/README.md (if exists)",
                 "",
             ])
@@ -63,31 +72,31 @@ class ImplDocsVerify(VerifyBase):
             ])
 
         # Add check-specific guidance
-        if "claude.md" in check.lower() and "tabular" in check.lower():
+        if "memory" in check.lower() and any(
+            word in check.lower() for word in ("exists", "missing", "referenced")
+        ):
             guidance.extend([
-                "CLAUDE.MD FORMAT CHECK:",
-                "  Must use tabular index format:",
-                "  | File | Contents (WHAT) | Read When (WHEN) |",
-                "  | ---- | --------------- | ---------------- |",
-                "  - FAIL if prose instead of table",
-                "  - FAIL if overview >1 sentence",
+                "MEMORY EXISTENCE CHECK:",
+                "  - FAIL if a modified directory has no <dir>/core memory",
+                "  - FAIL if mem:core has no bullet referencing <dir>/core",
+                "  If Serena is unavailable, report 'memory index unverifiable: no Serena'.",
                 "",
             ])
-        elif "forbidden section" in check.lower():
+        elif "memory" in check.lower() and any(
+            word in check.lower() for word in ("style", "when-to-read")
+        ):
             guidance.extend([
-                "FORBIDDEN SECTIONS CHECK:",
-                "  CLAUDE.md must NOT have:",
-                "  - 'Key Invariants' section",
-                "  - 'Dependencies' section",
-                "  - 'Constraints' section",
-                "  These belong in README.md, not CLAUDE.md.",
+                "MEMORY STYLE CHECK:",
+                "  - FAIL if a memory states when to read itself",
+                "  - FAIL if a memory uses prose paragraphs instead of dense bullets",
+                "  - FAIL if a mem: reference lacks a when-to-read in the referring text",
                 "",
             ])
-        elif "overview" in check.lower() and "one sentence" in check.lower():
+        elif "trigger" in check.lower():
             guidance.extend([
-                "OVERVIEW LENGTH CHECK:",
-                "  CLAUDE.md overview must be ONE sentence max.",
-                "  Count sentences in Overview section.",
+                "TRIGGER CHECK:",
+                "  Each file bullet must carry a task-based WHEN",
+                "  (action verbs: debugging, adding, modifying).",
                 "",
             ])
         elif "temporal" in check.lower():

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_verify.py
+++ b/skills/scripts/skills/planner/quality_reviewer/impl_docs_qr_verify.py
@@ -43,4 +43,6 @@
                 f"    cat {state_dir}/plan.json | jq '{{ik: .invisible_knowledge, milestones: .milestones[].files}}'",
                 "",
+                # QR is read-only on memories: the technical-writer is the one
+                # memory writer, and a second writer here would race with it.
                 "  Read the memory index via mcp__serena__serena_repl (read-only):",
                 "    s.mem.read_memory('core') and the <dir>/core memory of each",

```


**CC-M-003-005** (skills/scripts/skills/planner/shared/plan_scope.py) - implements CI-M-003-005

**Code:**

```diff
--- a/skills/scripts/skills/planner/shared/plan_scope.py
+++ b/skills/scripts/skills/planner/shared/plan_scope.py
@@ -65,16 +65,17 @@
 
 
 def _companions(plan: dict, scope: dict[str, list[str]]) -> list[str]:
-    """CLAUDE.md and README.md paths beside every scoped file, plus plan README entries.
-
-    Called for docs-phase fix mode, where index and README updates accompany
-    code files and are not listed in any milestone.
+    """README.md paths beside every scoped file, plus plan README entries.
+
+    Called for docs-phase fix mode, where README updates accompany code files
+    and are not listed in any milestone. The memory index is not a companion:
+    memory writes land in .serena/memories outside the git tree, so the scope
+    check never sees them.
     """
     dirs = {posixpath.dirname(p) for paths in scope.values() for p in paths}
     found = set()
     for d in dirs:
-        for name in ("CLAUDE.md", "README.md"):
-            found.add(posixpath.join(d, name) if d else name)
+        found.add(posixpath.join(d, "README.md") if d else "README.md")
     # readme_entries[].path names a directory whose README.md the plan owns
     found.update(posixpath.join(r["path"], "README.md")
                  for r in plan.get("readme_entries", []) if r.get("path"))
@@ -176,8 +177,10 @@
     WHY shared: both fix scripts must give the same revert rule, and a
     divergent copy would let one revert paths the other keeps. docs=True adds
     --docs so the check counts documentation companions as in scope: docs-phase
-    fixes update CLAUDE.md and README.md files beside code, and no milestone
-    lists them, so without --docs the revert rule would delete valid doc edits.
+    fixes update README.md files beside code, and no milestone lists them, so
+    without --docs the revert rule would delete valid doc edits. Memory index
+    writes land in .serena/memories outside the git tree, so the check never
+    sees them.
 
     Called by fix-mode step 3 of exec_implement_qr_fix and exec_docs_qr_fix.
     """

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/shared/plan_scope.py
+++ b/skills/scripts/skills/planner/shared/plan_scope.py
@@ -73,3 +73,4 @@
     check never sees them.
     """
+    # Directories come from scoped files only, so unrelated READMEs stay out of scope.
     dirs = {posixpath.dirname(p) for paths in scope.values() for p in paths}

```


**CC-M-003-006** (skills/scripts/tests/test_plan_scope.py) - implements CI-M-003-006

**Code:**

```diff
--- a/skills/scripts/tests/test_plan_scope.py
+++ b/skills/scripts/tests/test_plan_scope.py
@@ -71,7 +71,8 @@
     def test_doc_companions(self, tmp_path):
         _write(tmp_path, _plan(files=["pkg/a.py"], readme=["other"]))
         text = format_plan_file_scope(str(tmp_path), include_doc_companions=True)
-        assert "pkg/CLAUDE.md" in text and "other/README.md" in text
+        assert "pkg/README.md" in text and "other/README.md" in text
+        assert "pkg/CLAUDE.md" not in text
 
 
 class TestParsePorcelain:
@@ -147,7 +148,7 @@
     @pytest.mark.parametrize("module,phase,scope_marker,companion,step3_markers", [
         (exec_implement_qr_fix, "impl-code", "scope-baseline-code.txt", None,
          ["git -C ROOT status --porcelain", "skills.planner.shared.plan_scope", "OUT OF SCOPE"]),
-        (exec_docs_qr_fix, "impl-docs", "scope-baseline-docs.txt", "pkg/CLAUDE.md",
+        (exec_docs_qr_fix, "impl-docs", "scope-baseline-docs.txt", "pkg/README.md",
          ["--phase docs --docs", "OUT OF SCOPE"]),
     ])
     def test_fix_steps(self, tmp_path, module, phase, scope_marker, companion, step3_markers):

```

**Documentation:**

```diff
--- a/skills/scripts/tests/test_plan_scope.py
+++ b/skills/scripts/tests/test_plan_scope.py
@@ -71,3 +71,4 @@
     def test_doc_companions(self, tmp_path):
+        # Only README.md is a companion: the memory index lives outside the git tree.
         _write(tmp_path, _plan(files=["pkg/a.py"], readme=["other"]))
         text = format_plan_file_scope(str(tmp_path), include_doc_companions=True)

```


**CC-M-003-007** (skills/scripts/skills/planner/architect/plan_design_execute.py) - implements CI-M-003-007

**Code:**

```diff
--- a/skills/scripts/skills/planner/architect/plan_design_execute.py
+++ b/skills/scripts/skills/planner/architect/plan_design_execute.py
@@ -83,7 +83,9 @@
                 "",
                 "Read project context files to understand structure:",
                 "  - Project root CLAUDE.md",
-                "  - Subdirectory CLAUDE.md files in relevant areas",
+                "  - Memories via s.mem.list_memories() then s.mem.read_memory('core') and the",
+                "    directory memories for relevant areas (skip when Serena is unavailable)",
+                "  - README.md files in relevant directories",
                 "  - All paths in context.json reference_docs field (if any)",
                 "",
                 "CONTEXT.JSON CONTRACT: READ-ONLY.",
@@ -134,7 +136,7 @@
                 "",
                 "DISCOVER testing strategy from:",
                 "  - User conversation hints",
-                "  - Project CLAUDE.md / README.md",
+                "  - Project README.md / root CLAUDE.md / project memories",
                 "  - conventions/structural.md domain='testing-strategy'",
                 "",
                 "If testing approach is unclear, use <needs_user_input> to ask.",

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/architect/plan_design_execute.py
+++ b/skills/scripts/skills/planner/architect/plan_design_execute.py
@@ -83,3 +83,4 @@
                 "",
                 "Read project context files to understand structure:",
+                # Architect reads memories only; the impl-docs technical-writer is the single memory writer.
                 "  - Project root CLAUDE.md",

```


**CC-M-003-008** (skills/scripts/skills/planner/quality_reviewer/plan_code_qr_decompose.py) - implements CI-M-003-008

**Code:**

```diff
--- a/skills/scripts/skills/planner/quality_reviewer/plan_code_qr_decompose.py
+++ b/skills/scripts/skills/planner/quality_reviewer/plan_code_qr_decompose.py
@@ -36,7 +36,7 @@
 
 OUT OF SCOPE (already verified in plan-docs phase):
   - Documentation quality (temporal contamination, WHY-not-WHAT)
-  - README/CLAUDE.md content
+  - README/memory index content
   - Invisible knowledge coverage"""
 
 

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/quality_reviewer/plan_code_qr_decompose.py
+++ b/skills/scripts/skills/planner/quality_reviewer/plan_code_qr_decompose.py
@@ -37,3 +37,4 @@
 OUT OF SCOPE (already verified in plan-docs phase):
   - Documentation quality (temporal contamination, WHY-not-WHAT)
   - README/memory index content
+  (impl-docs QR verifies the memory index after the technical-writer runs)

```


**CC-M-003-009** (skills/scripts/skills/lib/conventions.py) - implements CI-M-003-009

**Code:**

```diff
--- a/skills/scripts/skills/lib/conventions.py
+++ b/skills/scripts/skills/lib/conventions.py
@@ -4,7 +4,7 @@
 .claude/conventions/ (not skill-specific resources directories).
 
 Available conventions:
-- documentation.md: CLAUDE.md/README.md format specification
+- documentation.md: root CLAUDE.md, memory index and README.md specification
 - structural.md: Code quality conventions (god object, testing, etc.)
 - temporal.md: Comment hygiene (timeless present rule)
 - severity.md: MUST/SHOULD/COULD severity definitions

```

**Documentation:**

```diff
--- a/skills/scripts/skills/lib/conventions.py
+++ b/skills/scripts/skills/lib/conventions.py
@@ -6,3 +6,4 @@
 Available conventions:
 - documentation.md: root CLAUDE.md, memory index and README.md specification
+  (single authoritative format spec for all skills)
 - structural.md: Code quality conventions (god object, testing, etc.)

```


**CC-M-003-010** (skills/scripts/skills/planner/README.md) - implements CI-M-003-010

**Code:**

```diff
--- a/skills/scripts/skills/planner/README.md
+++ b/skills/scripts/skills/planner/README.md
@@ -167,6 +167,8 @@
 | 9    | impl-docs-qr-route      | `qr_route_step()`         | -                 | Orchestrator     |
 | 10   | wave-next               | `wave_next_step()`        | -                 | Orchestrator     |
 
+The TW phase (step 6) updates the memory index (`<dir>/core`, `mem:core`) and README.md. The impl-docs dispatch is the single memory writer.
+
 Reconciliation (validating existing code against the plan before executing)
 is not a numbered step: step 1 re-invoked with `--reconciliation-check`
 emits a per-milestone `exec_reconcile.py` dispatch block.

```

**Documentation:**

```diff
--- a/skills/scripts/skills/planner/README.md
+++ b/skills/scripts/skills/planner/README.md
@@ -170,3 +170,6 @@
 The TW phase (step 6) updates the memory index (`<dir>/core`, `mem:core`) and README.md. The impl-docs dispatch is the single memory writer.
 
+Step 9 routes a failing impl-docs QR back to step 6, so fix mode re-enters the
+same single dispatch and a second writer never exists.
+
 Reconciliation (validating existing code against the plan before executing)

```


**CC-M-003-011** (skills/planner/resources/plan-format.md) - implements CI-M-003-011

**Code:**

```diff
--- a/skills/planner/resources/plan-format.md
+++ b/skills/planner/resources/plan-format.md
@@ -243,7 +243,7 @@
    more_existing_code()
 ```
 
-Documentation-only milestones (ALL files are .md, .rst, .txt, or CLAUDE.md):
+Documentation-only milestones (ALL files are .md, .rst or .txt, or the milestone is a memory index update):
 - Code Intent/Changes section states: "Documentation milestone - no code changes."
 - Milestone MUST have `Delegated to:` field (typically `@agent-technical-writer`)
 
@@ -257,7 +257,7 @@
 
 **Files**:
 
-- `path/to/CLAUDE.md` (index updates -- in same directory as code)
+- `mem:core` and `<dir>/core` for each modified directory (memory index; not git-tracked)
 - `path/to/README.md` (if Invisible Knowledge section has content -- in same
   directory as code)
 
@@ -268,12 +268,12 @@
 <file working-dir=".claude" uri="conventions/documentation.md" />
 
 Key deliverables:
-- CLAUDE.md: Pure navigation index (tabular format)
+- Memory index: bullets with WHAT/WHEN for each modified directory
 - README.md: Invisible knowledge (if IK section non-empty)
 
 **Acceptance Criteria**:
 
-- CLAUDE.md is tabular index only (no prose sections)
+- A `<dir>/core` memory exists and is referenced from `mem:core` for every modified directory (or `Index: SKIPPED: no Serena` is reported)
 - README.md exists in each directory with invisible knowledge
 - README.md is self-contained (no external references)
 - Architecture diagrams in README.md match plan's Invisible Knowledge section

```

**Documentation:**

```diff
--- a/skills/planner/resources/plan-format.md
+++ b/skills/planner/resources/plan-format.md
@@ -270,3 +270,4 @@
 Key deliverables:
 - Memory index: bullets with WHAT/WHEN for each modified directory
 - README.md: Invisible knowledge (if IK section non-empty)
+  (memories are machine-local; README.md is the committed record)

```


**CC-M-003-012** (skills/planner/README.md) - implements CI-M-003-010

**Code:**

```diff
--- a/skills/planner/README.md
+++ b/skills/planner/README.md
@@ -60,7 +60,7 @@ After planning completes and context clears (`/clear`), execution proceeds:
 | Milestone Execution    | Delegate to agents, run tests; repeat until all complete        |
 | Post-Implementation QR | Quality review of implemented code                              |
 | Issue Resolution       | (conditional) Present issues, collect decisions, delegate fixes |
-| Documentation          | Technical writer updates CLAUDE.md/README.md                    |
+| Documentation          | Technical writer updates README.md and the memory index         |
 | Retrospective          | Present execution summary                                       |
 
 I designed the coordinator to never write code directly -- it delegates to

```

**Documentation:**

```diff
--- a/skills/planner/README.md
+++ b/skills/planner/README.md
@@ -63,2 +63,4 @@
 | Documentation          | Technical writer updates README.md and the memory index         |
 | Retrospective          | Present execution summary                                       |
+
+Memory index updates need Serena; without it the documentation step updates README.md only.

```


### Milestone 4: Retire doc-sync; bootstrap via Serena onboarding and codebase-analysis; README

**Files**: skills/doc-sync/SKILL.md, skills/doc-sync/README.md, skills/doc-sync/CLAUDE.md, skills/doc-sync/references/CLAUDE.md, skills/doc-sync/references/trigger-patterns.md, skills/scripts/skills/doc_sync/__init__.py, skills/scripts/skills/codebase_analysis/analyze.py, skills/codebase-analysis/SKILL.md, README.md

**Flags**: needs-rationale

**Requirements**:

- skills/doc-sync and skills/scripts/skills/doc_sync are absent from the tree
- codebase-analysis step 4 persists the synthesized summary into memories following mem:memory_maintenance
- README.md Context Hygiene and the former Doc Sync section describe the memory index and the bootstrap path
- README.md Container Environments invariants and the @claude-env.md import line are untouched

**Acceptance Criteria**:

- test -e skills/doc-sync fails and test -e skills/scripts/skills/doc_sync fails
- grep -rn doc-sync README.md skills/ returns no hits
- python3 -m skills.codebase_analysis.analyze --step 4 output names s.mem.write_memory and mem:core and mem:memory_maintenance
- README.md mentions CLAUDE.md only for the root file and claude-env.md
- cd skills/scripts && pytest tests/ -v passes

**Tests**:

- unit: conftest SKILL_MODULES smoke covers analyze.py step 4; manual: grep assertions in acceptance criteria

#### Code Intent

- **CI-M-004-001** `skills/doc-sync/SKILL.md::deletion`: File absent; the whole skills/doc-sync/ directory (SKILL.md, README.md, CLAUDE.md, references/CLAUDE.md, references/trigger-patterns.md) is removed from the tree with git rm. (refs: DL-005, DL-007)
- **CI-M-004-002** `skills/scripts/skills/doc_sync/__init__.py::deletion`: File absent; the empty skills/scripts/skills/doc_sync package directory is removed (its __pycache__ is gitignored and deleted locally). (refs: DL-005)
- **CI-M-004-003** `skills/scripts/skills/codebase_analysis/analyze.py::SYNTHESIZE_INSTRUCTIONS`: After the summary format, a PERSIST block instructs the main session: when mcp__serena__serena_repl is available, read mem:memory_maintenance via s.mem.read_memory, then s.mem.list_memories() and s.mem.read_memory('core') if present; name memories by directory path relative to the Serena project root (nearest .serena/ above the analyzed tree; subtree prefix when the repository sits inside a larger project) plus /core; write or edit mem:core and one <dir>/core memory per major directory from the Structure section with dense bullets (WHAT; read when <trigger>), referencing README.md paths for invisible knowledge, using s.mem.write_memory for absent memories and s.mem.edit_memory for present ones; stable, non-obvious facts only. Stale-graph handling: after writing, list every pre-existing memory that mem:core (directly or transitively) does not reference, print them as stale candidates with their topic folders, and ask the user before calling s.mem.delete_memory on any of them; never delete memory_maintenance. If Serena is unavailable, state so once and keep the summary in chat. A comment above the constant records that this step is the main session's and is therefore the permitted writer. STATIC_STEPS and conftest smoke behaviour unchanged. (refs: DL-005, DL-012, DL-013)
- **CI-M-004-004** `skills/codebase-analysis/SKILL.md::description and body`: Body adds one sentence: the synthesize step persists findings as Serena memories (mem:core graph) when Serena is configured, which is how a repository's navigation index is bootstrapped; description trigger list adds 'bootstrap project memories'. (refs: DL-005)
- **CI-M-004-005** `README.md::Context Hygiene, LLM-navigable documentation paragraph, Doc Sync section`: Context Hygiene describes: root CLAUDE.md (loaded at launch; commands and top-level index); project memories under .serena/memories as the navigation index (mem:core graph root, <dir>/core per directory named relative to the Serena project root; names arrive with Serena's initial_instructions, read on demand; ~200 tokens each) with the rationale that Claude Code only auto-loads nested CLAUDE.md on host file tools, which the Serena-first navigation policy never triggers; README.md as committed invisible knowledge (~500 tokens) that wins over a memory on conflict. States the single-writer invariant (technical-writer impl-docs pass; main session for bootstrap) and that memories are machine-local so root CLAUDE.md + README.md remain the Serena-less baseline. LLM-navigable paragraph reads 'Project memories tell the LLM which files matter for a given task'. The Doc Sync section is replaced by a Memory Index Bootstrap section: in the main session run Serena onboarding (s.mem.onboarding) or the codebase-analysis skill, whose synthesize step persists findings; before the first bootstrap on a workspace that already holds memories, list them (s.mem.list_memories) and treat any memory not reachable from mem:core afterwards as stale (delete with s.mem.delete_memory after confirming, keep memory_maintenance); run `serena memories check` for dangling references; README.md audits are a manual task. Container Environments section, its invariants and the @claude-env.md import text are unchanged. (refs: DL-001, DL-005, DL-006, DL-013)

#### Code Changes

**CC-M-004-001** (skills/scripts/skills/doc_sync/__init__.py) - implements CI-M-004-002

**Code:**

```diff
diff --git a/skills/scripts/skills/doc_sync/__init__.py b/skills/scripts/skills/doc_sync/__init__.py
deleted file mode 100644
index e69de29..0000000

```

**Documentation:**

```diff
--- a/skills/scripts/skills/doc_sync/__init__.py
+++ /dev/null

```


**CC-M-004-002** (skills/scripts/skills/codebase_analysis/analyze.py) - implements CI-M-004-003

**Code:**

```diff
--- a/skills/scripts/skills/codebase_analysis/analyze.py
+++ b/skills/scripts/skills/codebase_analysis/analyze.py
@@ -170,6 +170,8 @@
 
 # --- STEP 4: SYNTHESIZE ------------------------------------------------------
 
+# This step runs in the main session, which is the permitted memory writer
+# (conventions/code-navigation.md Role Rules); sub-agents never run it.
 SYNTHESIZE_INSTRUCTIONS = (
     "OUTPUT structured summary:\n"
     "\n"
@@ -194,7 +196,24 @@
     "  - Summary addresses user's original intent\n"
     "  - All sections present with concrete findings\n"
     "  - Framing is understanding-focused (not auditing)\n"
-    "  - Facts and observations (not judgments)"
+    "  - Facts and observations (not judgments)\n"
+    "\n"
+    "PERSIST the findings when mcp__serena__serena_repl is available:\n"
+    "  1. s.mem.read_memory for mem:memory_maintenance (style rules), then\n"
+    "     s.mem.list_memories() and s.mem.read_memory('core') if present\n"
+    "  2. Name memories by directory path relative to the Serena project root\n"
+    "     (nearest .serena/ above the analyzed tree; subtree prefix when the\n"
+    "     repository sits inside a larger project) plus /core\n"
+    "  3. Write or edit mem:core and one <dir>/core memory per major directory\n"
+    "     from the Structure section: dense bullets (WHAT; read when <trigger>),\n"
+    "     README.md paths for invisible knowledge; s.mem.write_memory for absent\n"
+    "     memories, s.mem.edit_memory for present ones; stable, non-obvious\n"
+    "     facts only\n"
+    "  4. Stale graph: list every pre-existing memory that mem:core (directly or\n"
+    "     transitively) does not reference, print them as stale candidates with\n"
+    "     their topic folders, and ask the user before calling\n"
+    "     s.mem.delete_memory on any of them; never delete memory_maintenance\n"
+    "If Serena is unavailable, state so once and keep the summary in chat."
 )
 
 

```

**Documentation:**

```diff
--- a/skills/scripts/skills/codebase_analysis/analyze.py
+++ b/skills/scripts/skills/codebase_analysis/analyze.py
@@ -173,3 +173,4 @@
 # This step runs in the main session, which is the permitted memory writer
 # (conventions/code-navigation.md Role Rules); sub-agents never run it.
+# Persisting here bootstraps a repository's memory index.
 SYNTHESIZE_INSTRUCTIONS = (

```


**CC-M-004-003** (skills/doc-sync/SKILL.md) - implements CI-M-004-001

**Code:**

```diff
--- a/skills/doc-sync/SKILL.md
+++ /dev/null
@@ -1,222 +0,0 @@
----
-name: doc-sync
-description: Synchronizes docs across a repository. Use when user asks to sync docs.
----
-
-# Doc Sync
-
-Maintains the CLAUDE.md navigation hierarchy and README.md invisible knowledge
-docs across a repository. This skill is self-contained and performs all
-documentation work directly.
-
-## Documentation Conventions
-
-For authoritative CLAUDE.md and README.md format specification:
-
-<file working-dir=".claude" uri="conventions/documentation.md" />
-
-The conventions/ directory contains all universal documentation standards.
-
-## Scope Resolution
-
-Determine scope FIRST:
-
-| User Request                                            | Scope                                     |
-| ------------------------------------------------------- | ----------------------------------------- |
-| "sync docs" / "update documentation" / no specific path | REPOSITORY-WIDE                           |
-| "sync docs in src/validator/"                           | DIRECTORY: src/validator/ and descendants |
-| "update CLAUDE.md for parser.py"                        | FILE: single file's parent directory      |
-
-For REPOSITORY-WIDE scope, perform a full audit. For narrower scopes, operate only within the specified boundary.
-
-## Workflow
-
-### Phase 1: Discovery
-
-Map directories requiring CLAUDE.md verification:
-
-```bash
-# Find all directories (excluding .git, node_modules, __pycache__, etc.)
-find . -type d \( -name .git -o -name node_modules -o -name __pycache__ -o -name .venv -o -name target -o -name dist -o -name build \) -prune -o -type d -print
-```
-
-For each directory in scope, record:
-
-1. Does CLAUDE.md exist?
-2. If yes, does it have the required table-based index structure?
-3. What files/subdirectories exist that need indexing?
-
-### Phase 2: Audit
-
-For each directory, check for drift and misplaced content:
-
-```
-<audit_check dir="[path]">
-CLAUDE.md exists: [YES/NO]
-Has table-based index: [YES/NO]
-Files in directory: [list]
-Files in index: [list]
-Missing from index: [list]
-Stale in index (file deleted): [list]
-Triggers are task-oriented: [YES/NO/PARTIAL]
-Contains misplaced content: [YES/NO] (architecture/design docs that belong in README.md)
-README.md exists: [YES/NO]
-README.md warranted: [YES/NO] (invisible knowledge present?)
-</audit_check>
-```
-
-### Phase 3: Content Migration
-
-**Critical:** If CLAUDE.md contains content that does NOT belong there, migrate it:
-
-Content that MUST be moved from CLAUDE.md to README.md:
-
-- Architecture explanations or diagrams
-- Design decision documentation
-- Component interaction descriptions
-- Overview sections with prose (beyond one sentence)
-- Invariants or rules documentation
-- Any "why" explanations beyond simple triggers
-- Key Invariants sections
-- Dependencies sections (explanatory -- index can note dependencies exist)
-- Constraints sections
-- Purpose sections with prose (beyond one sentence)
-- Any bullet-point lists explaining rationale
-
-Content that MAY stay in CLAUDE.md (operational sections):
-
-- Build commands specific to this directory
-- Test commands specific to this directory
-- Regeneration/sync commands (e.g., protobuf regeneration)
-- Deploy commands
-- Other copy-pasteable procedural commands
-
-**Test:** Ask "is this explaining WHY or telling HOW?" Explanatory content
-(architecture, decisions, rationale) goes to README.md. Operational content
-(commands, procedures) stays in CLAUDE.md.
-
-Migration process:
-
-1. Identify misplaced content in CLAUDE.md
-2. Create or update README.md with the architectural content
-3. Strip CLAUDE.md down to pure index format
-4. Add README.md to the CLAUDE.md index table
-
-### Phase 4: Index Updates
-
-For each directory needing work:
-
-**Creating/Updating CLAUDE.md:**
-
-1. Use the appropriate template (ROOT or SUBDIRECTORY)
-2. Populate tables with all files and subdirectories
-3. Write "What" column: factual content description
-4. Write "When to read" column: action-oriented triggers
-5. If README.md exists, include it in the Files table
-
-**Creating README.md (when invisible knowledge exists):**
-
-1. Verify invisible knowledge exists (semantic trigger, not structural)
-2. Document architecture, design decisions, invariants, tradeoffs
-3. Apply the content test: remove anything visible from code
-4. Keep as concise as possible while capturing all invisible knowledge
-5. Must be self-contained: do not reference external authoritative sources
-
-### Phase 5: Verification
-
-After all updates complete, verify:
-
-1. Every directory in scope has CLAUDE.md
-2. All CLAUDE.md files use table-based index format (pure navigation)
-3. No drift remains (files <-> index entries match)
-4. No misplaced content in CLAUDE.md (explanatory prose moved to README.md)
-5. README.md files are indexed in their parent CLAUDE.md
-6. CLAUDE.md contains only: one-sentence overview + tabular index + operational sections
-7. README.md exists wherever invisible knowledge was identified
-8. README.md files are self-contained (no external authoritative references)
-
-## Output Format
-
-```
-## Doc Sync Report
-
-### Scope: [REPOSITORY-WIDE | directory path]
-
-### Changes Made
-- CREATED: [list of new CLAUDE.md files]
-- UPDATED: [list of modified CLAUDE.md files]
-- MIGRATED: [list of content moved from CLAUDE.md to README.md]
-- CREATED: [list of new README.md files]
-- FLAGGED: [any issues requiring human decision]
-
-### Verification
-- Directories audited: [count]
-- CLAUDE.md coverage: [count]/[total] (100%)
-- CLAUDE.md format: [count] pure index / [count] needed migration
-- Drift detected: [count] entries fixed
-- Content migrations: [count] (prose moved to README.md)
-- README.md files: [count] (wherever invisible knowledge exists)
-- Self-contained: [YES/NO] (no external authoritative references)
-```
-
-## Exclusions
-
-DO NOT create CLAUDE.md for:
-
-- Generated files directories (dist/, build/, compiled outputs)
-- Vendored dependencies (node_modules/, vendor/, third_party/)
-- Git internals (.git/)
-- IDE/editor configs (.idea/, .vscode/ unless project-specific settings)
-- **Stub directories** (contain only `.gitkeep` or no code files) - these do not
-  require CLAUDE.md until code is added
-
-DO NOT index (skip these files in CLAUDE.md):
-
-- Generated files (_.generated._, compiled outputs)
-- Vendored dependency files
-
-DO index:
-
-- Hidden config files that affect development (.eslintrc, .env.example, .gitignore)
-- Test files and test directories
-- Documentation files (including README.md)
-
-## Anti-Patterns
-
-### Index Anti-Patterns
-
-**Too vague (matches everything):**
-
-```markdown
-| `config/` | Configuration | Working with configuration |
-```
-
-**Content description instead of trigger:**
-
-```markdown
-| `cache.rs` | Contains the LRU cache implementation | - |
-```
-
-**Missing action verb:**
-
-```markdown
-| `parser.py` | Input parsing | Input parsing and format handling |
-```
-
-### Correct Examples
-
-```markdown
-| `cache.rs` | LRU cache with O(1) get/set | Implementing caching, debugging misses, tuning eviction |
-| `config/` | YAML config parsing, env overrides | Adding config options, changing defaults, debugging config loading |
-```
-
-## When NOT to Use This Skill
-
-- Single file documentation (inline comments, docstrings) - handle directly
-- Code comments - handle directly
-- Function/module docstrings - handle directly
-- This skill is for CLAUDE.md/README.md synchronization specifically
-
-## Reference
-
-For additional trigger pattern examples, see `references/trigger-patterns.md`.
--- a/skills/doc-sync/README.md
+++ /dev/null
@@ -1,46 +0,0 @@
-# Doc Sync
-
-The CLAUDE.md/README.md hierarchy is central to context hygiene. CLAUDE.md files
-are pure indexes -- tabular navigation with "What" and "When to read" columns
-that help LLMs (and humans) find relevant files without loading everything.
-README.md files capture invisible knowledge: architecture decisions, design
-tradeoffs, and invariants that are not apparent from reading code.
-
-The doc-sync skill audits and synchronizes this hierarchy across a repository.
-
-## How It Works
-
-The skill operates in five phases:
-
-1. **Discovery** -- Maps all directories, identifies missing or outdated
-   CLAUDE.md files
-2. **Audit** -- Checks for drift (files added/removed but not indexed),
-   misplaced content (architecture docs in CLAUDE.md instead of README.md)
-3. **Migration** -- Moves architectural content from CLAUDE.md to README.md
-4. **Update** -- Creates/updates indexes with proper tabular format
-5. **Verification** -- Confirms complete coverage and correct structure
-
-## When to Use
-
-Use this skill for:
-
-- **Bootstrapping** -- Adopting this workflow on an existing repository
-- **After bulk changes** -- Major refactors, directory restructuring
-- **Periodic audits** -- Checking for documentation drift
-- **Onboarding** -- Before starting work on an unfamiliar codebase
-
-If you use the planning workflow consistently, the technical writer agent
-maintains documentation as part of execution. As such, doc-sync is primarily for
-bootstrapping or recovery -- not routine use.
-
-## Example Usage
-
-```
-Use your doc-sync skill to synchronize documentation across this repository
-```
-
-For targeted updates:
-
-```
-Use your doc-sync skill to update documentation in src/validators/
-```
--- a/skills/doc-sync/CLAUDE.md
+++ /dev/null
@@ -1,16 +0,0 @@
-# doc-sync/
-
-Cross-repository documentation synchronization skill.
-
-## Files
-
-| File        | What                               | When to read                 |
-| ----------- | ---------------------------------- | ---------------------------- |
-| `SKILL.md`  | Skill activation and full workflow | Using this skill             |
-| `README.md` | Architecture and design decisions  | Understanding skill behavior |
-
-## Subdirectories
-
-| Directory     | What                     | When to read                  |
-| ------------- | ------------------------ | ----------------------------- |
-| `references/` | Trigger pattern examples | Writing better index triggers |
--- a/skills/doc-sync/references/CLAUDE.md
+++ /dev/null
@@ -1,9 +0,0 @@
-# references/
-
-Reference materials for doc-sync skill.
-
-## Files
-
-| File                  | What                            | When to read                               |
-| --------------------- | ------------------------------- | ------------------------------------------ |
-| `trigger-patterns.md` | Examples of good index triggers | Writing "When to read" column in CLAUDE.md |
--- a/skills/doc-sync/references/trigger-patterns.md
+++ /dev/null
@@ -1,125 +0,0 @@
-# Trigger Patterns Reference
-
-Examples of well-formed triggers for CLAUDE.md index table entries.
-
-## Column Formula
-
-| File         | What                             | When to read                          |
-| ------------ | -------------------------------- | ------------------------------------- |
-| `[filename]` | [noun-based content description] | [action verb] [specific context/task] |
-
-## Action Verbs by Category
-
-### Implementation Tasks
-
-implementing, adding, creating, building, writing, extending
-
-### Modification Tasks
-
-modifying, updating, changing, refactoring, migrating
-
-### Debugging Tasks
-
-debugging, troubleshooting, investigating, diagnosing, fixing
-
-### Understanding Tasks
-
-understanding, learning, reviewing, analyzing, exploring
-
-## Examples by File Type
-
-### Source Code Files
-
-| File           | What                                | When to read                                                                       |
-| -------------- | ----------------------------------- | ---------------------------------------------------------------------------------- |
-| `cache.rs`     | LRU cache with O(1) operations      | Implementing caching, debugging cache misses, modifying eviction policy            |
-| `auth.rs`      | JWT validation, session management  | Implementing login/logout, modifying token validation, debugging auth failures     |
-| `parser.py`    | Input parsing, format detection     | Modifying input parsing, adding new input formats, debugging parse errors          |
-| `validator.py` | Validation rules, constraint checks | Adding validation rules, modifying validation logic, understanding validation flow |
-
-### Configuration Files
-
-| File           | What                             | When to read                                                                  |
-| -------------- | -------------------------------- | ----------------------------------------------------------------------------- |
-| `config.toml`  | Runtime config options, defaults | Adding new config options, modifying defaults, debugging configuration issues |
-| `.env.example` | Environment variable template    | Setting up development environment, adding new environment variables          |
-| `Cargo.toml`   | Rust dependencies, build config  | Adding dependencies, modifying build configuration, debugging build issues    |
-
-### Test Files
-
-| File                 | What                        | When to read                                                                     |
-| -------------------- | --------------------------- | -------------------------------------------------------------------------------- |
-| `test_cache.py`      | Cache unit tests            | Adding cache tests, debugging test failures, understanding cache behavior        |
-| `integration_tests/` | Cross-component test suites | Adding integration tests, debugging cross-component issues, validating workflows |
-
-### Documentation Files
-
-| File              | What                                     | When to read                                                                             |
-| ----------------- | ---------------------------------------- | ---------------------------------------------------------------------------------------- |
-| `README.md`       | Architecture, design decisions           | Understanding architecture, design decisions, component relationships                    |
-| `ARCHITECTURE.md` | System design, component boundaries      | Understanding system design, component boundaries, data flow                             |
-| `API.md`          | Endpoint specs, request/response formats | Implementing API endpoints, understanding request/response formats, debugging API issues |
-
-### Index Files (cross-cutting concerns)
-
-| File                      | What                               | When to read                                                                    |
-| ------------------------- | ---------------------------------- | ------------------------------------------------------------------------------- |
-| `error-handling-index.md` | Error handling patterns reference  | Understanding error handling patterns, failure modes, error recovery strategies |
-| `performance-index.md`    | Performance optimization reference | Optimizing latency, throughput, resource usage, understanding cost models       |
-| `security-index.md`       | Security patterns reference        | Implementing authentication, encryption, threat mitigation, compliance features |
-
-## Examples by Directory Type
-
-### Feature Directories
-
-| Directory  | What                                    | When to read                                                                          |
-| ---------- | --------------------------------------- | ------------------------------------------------------------------------------------- |
-| `auth/`    | Authentication, authorization, sessions | Implementing authentication, authorization, session management, debugging auth issues |
-| `api/`     | HTTP endpoints, request handling        | Implementing endpoints, modifying request handling, debugging API responses           |
-| `storage/` | Persistence, data access layer          | Implementing persistence, modifying data access, debugging storage issues             |
-
-### Layer Directories
-
-| Directory   | What                          | When to read                                                                     |
-| ----------- | ----------------------------- | -------------------------------------------------------------------------------- |
-| `handlers/` | Request handlers, routing     | Implementing request handlers, modifying routing, debugging request processing   |
-| `models/`   | Data models, schemas          | Adding data models, modifying schemas, understanding data structures             |
-| `services/` | Business logic, service layer | Implementing business logic, modifying service interactions, debugging workflows |
-
-### Utility Directories
-
-| Directory  | What                              | When to read                                                                       |
-| ---------- | --------------------------------- | ---------------------------------------------------------------------------------- |
-| `utils/`   | Helper functions, common patterns | Needing helper functions, implementing common patterns, debugging utility behavior |
-| `scripts/` | Maintenance tasks, automation     | Running maintenance tasks, automating workflows, debugging script execution        |
-| `tools/`   | Development tools, CLI utilities  | Using development tools, implementing tooling, debugging tool behavior             |
-
-## Anti-Patterns
-
-### Too Vague (matches everything)
-
-| File       | What          | When to read               |
-| ---------- | ------------- | -------------------------- |
-| `config/`  | Configuration | Working with configuration |
-| `utils.py` | Utilities     | When you need utilities    |
-
-### Content Description Only (no trigger)
-
-| File       | What                                          | When to read |
-| ---------- | --------------------------------------------- | ------------ |
-| `cache.rs` | Contains the LRU cache implementation         | -            |
-| `auth.rs`  | Authentication logic including JWT validation | -            |
-
-### Missing Action Verb
-
-| File           | What             | When to read                      |
-| -------------- | ---------------- | --------------------------------- |
-| `parser.py`    | Input parsing    | Input parsing and format handling |
-| `validator.py` | Validation rules | Validation rules and constraints  |
-
-## Trigger Guidelines
-
-- Combine 2-4 triggers per entry using commas or "or"
-- Use action verbs: implementing, debugging, modifying, adding, understanding
-- Be specific: "debugging cache misses" not "debugging"
-- If more than 4 triggers needed, the file may be doing too much

```

**Documentation:**

```diff
--- a/skills/doc-sync/SKILL.md
+++ /dev/null

```


**CC-M-004-004** (skills/codebase-analysis/SKILL.md) - implements CI-M-004-004

**Code:**

```diff
--- a/skills/codebase-analysis/SKILL.md
+++ b/skills/codebase-analysis/SKILL.md
@@ -1,13 +1,13 @@
 ---
 name: codebase-analysis
-description: Invoke IMMEDIATELY via python script when user requests codebase understanding, architecture comprehension, or repository orientation. Do NOT explore first - the script orchestrates exploration.
+description: Invoke IMMEDIATELY via python script when user requests codebase understanding, architecture comprehension, repository orientation, or to bootstrap project memories. Do NOT explore first - the script orchestrates exploration.
 ---
 
 # Codebase Analysis
 
 Understanding-focused skill that builds foundational comprehension of codebase structure, patterns, flows, decisions, and context. Serves as foundation for downstream analysis skills (problem-analysis, refactor, etc.).
 
-When this skill activates, IMMEDIATELY invoke the script. The script IS the workflow.
+When this skill activates, IMMEDIATELY invoke the script. The script IS the workflow. The synthesize step persists findings as Serena memories (mem:core graph) when Serena is configured, which is how a repository's navigation index is bootstrapped.
 
 Invoke:
 

```

**Documentation:**

```diff
--- a/skills/codebase-analysis/SKILL.md
+++ b/skills/codebase-analysis/SKILL.md
@@ -10,3 +10,5 @@
 When this skill activates, IMMEDIATELY invoke the script. The script IS the workflow. The synthesize step persists findings as Serena memories (mem:core graph) when Serena is configured, which is how a repository's navigation index is bootstrapped.
 
+Without Serena the summary stays in chat and root CLAUDE.md + README.md remain the knowledge source.
+
 Invoke:

```


**CC-M-004-005** (README.md) - implements CI-M-004-005

**Code:**

```diff
--- a/README.md
+++ b/README.md
@@ -35,23 +35,35 @@
 with a fresh context, so architectural knowledge must be encoded somewhere
 persistent.
 
-I use a two-file pattern in every directory:
-
-**CLAUDE.md** -- Claude loads these automatically when entering a directory.
-Because they load whether needed or not, content must be minimal: a tabular
-index with short descriptions and triggers for when to open each file. When
-Claude opens `app/web/controller.py`, it retrieves just the indexes along that
-path -- not prose it might never need.
-
-**README.md** -- Invisible knowledge: architecture decisions, invariants not
-apparent from code. The test: if a developer could learn it by reading source
-files, it does not belong here. Claude reads these only when the CLAUDE.md
-trigger says to.
+I use three layers:
+
+**Root CLAUDE.md** -- Loaded at launch. Build/test commands and a top-level
+index.
+
+**Project memories** -- Serena memories under `.serena/memories` are the
+navigation index: `mem:core` is the graph root and `<dir>/core` memories
+describe one directory each, named by the directory path relative to the
+Serena project root. Memory names arrive with Serena's `initial_instructions`
+and each memory is read on demand (~200 tokens each). Claude Code only
+auto-loads a nested CLAUDE.md when a host file tool touches that directory,
+which the Serena-first navigation policy never triggers; the memory graph
+makes discoverability explicit instead.
+
+**README.md** -- Committed invisible knowledge: architecture decisions,
+invariants not apparent from code (~500 tokens). The test: if a developer
+could learn it by reading source files, it does not belong here. Claude reads
+these only when a memory bullet says to. README.md wins over a memory on
+conflict.
+
+Exactly one writer updates the memories at a time: the technical writer's
+impl-docs pass, or the main session when bootstrapping. Memories are
+machine-local, so root CLAUDE.md + README.md remain the baseline on hosts
+without Serena.
 
 The principle is just-in-time context. Indexes load automatically but stay
 small. Detailed knowledge loads only when relevant.
 
-The technical writer agent enforces token budgets: ~200 tokens for CLAUDE.md,
+The technical writer agent enforces token budgets: ~200 tokens per memory,
 ~500 for README.md, 100 for function docs, 150 for module docs. These limits
 force discipline -- if you are exceeding them, you are probably documenting what
 code already shows. Function docs include "use when..." triggers so the LLM
@@ -111,7 +123,7 @@
 this. The technical writer ensures documentation stays consistent.
 
 **LLM-navigable documentation.** Function docs include "use when..." triggers.
-CLAUDE.md files tell the LLM which files matter for a given task. The LLM stops
+Project memories tell the LLM which files matter for a given task. The LLM stops
 guessing which code is relevant.
 
 Is it better than writing code by hand? I think so, but I cannot speak for
@@ -358,31 +370,25 @@
 
 The skill was optimized using itself.
 
-### Doc Sync
-
-The CLAUDE.md/README.md hierarchy requires maintenance. The structure changes
-over time. Documentation drifts.
-
-The doc-sync skill audits and synchronizes documentation across a repository.
-
-Use it when:
-
-- Bootstrapping the workflow on an existing repository
-- After major refactors or directory restructuring
-- Periodic audits to check for documentation drift
+### Memory Index Bootstrap
+
+The memory index requires a starting point. A fresh clone has no memories
+until one is written.
+
+In the main session, run Serena onboarding (`s.mem.onboarding`) or the
+codebase-analysis skill, whose synthesize step persists findings as
+memories. Before the first bootstrap on a workspace that already holds
+memories, list them (`s.mem.list_memories`) and treat any memory not
+reachable from `mem:core` afterwards as stale: delete it with
+`s.mem.delete_memory` after confirming, and keep `memory_maintenance`. Run
+`serena memories check` to find dangling references.
 
 If you use the planning workflow consistently, the technical writer agent
-handles documentation as part of execution. Doc-sync is primarily for
-bootstrapping or recovery.
-
-```
-Use your doc-sync skill to synchronize documentation across this repository
-```
-
-For targeted updates:
-
-```
-Use your doc-sync skill to update documentation in src/validators/
+maintains the memories as part of execution. README.md audits are a manual
+task.
+
+```
+Use your codebase-analysis skill to bootstrap project memories for this repository
 ```
 
 ### Web Fetch

```

**Documentation:**

```diff
--- a/README.md
+++ b/README.md
@@ -387,2 +387,9 @@
 maintains the memories as part of execution. README.md audits are a manual
 task.
+
+Memories are machine-local and not committed, so each clone bootstraps its own.
+Memory names are relative to the nearest `.serena/` project root, not the git
+root, because two repositories in one Serena project share one namespace.
+No subdirectory CLAUDE.md files exist: no script reads them at runtime, and
+the memory index carries their role, including for the paper-index stubs
+under `skills/prompt-engineer/papers`.

```


### Milestone 5: Delete subdirectory CLAUDE.md files in claude-config

**Files**: .github/CLAUDE.md, .github/workflows/CLAUDE.md, agents/CLAUDE.md, conventions/CLAUDE.md, conventions/code-quality/CLAUDE.md, output-styles/CLAUDE.md, skills/CLAUDE.md, skills/arxiv-to-md/CLAUDE.md, skills/cc-history/CLAUDE.md, skills/codebase-analysis/CLAUDE.md, skills/decision-critic/CLAUDE.md, skills/deepthink/CLAUDE.md, skills/incoherence/CLAUDE.md, skills/planner/CLAUDE.md, skills/planner/resources/CLAUDE.md, skills/problem-analysis/CLAUDE.md, skills/prompt-engineer/CLAUDE.md, skills/prompt-engineer/papers/CLAUDE.md, skills/prompt-engineer/papers/context/CLAUDE.md, skills/prompt-engineer/papers/context/augmentation/CLAUDE.md, skills/prompt-engineer/papers/context/reframing/CLAUDE.md, skills/prompt-engineer/papers/correctness/CLAUDE.md, skills/prompt-engineer/papers/correctness/refinement/CLAUDE.md, skills/prompt-engineer/papers/correctness/sampling/CLAUDE.md, skills/prompt-engineer/papers/correctness/verification/CLAUDE.md, skills/prompt-engineer/papers/efficiency/CLAUDE.md, skills/prompt-engineer/papers/reasoning/CLAUDE.md, skills/prompt-engineer/papers/reasoning/decomposition/CLAUDE.md, skills/prompt-engineer/papers/reasoning/elicitation/CLAUDE.md, skills/prompt-engineer/papers/structure/CLAUDE.md, skills/prompt-engineer/references/CLAUDE.md, skills/prompt-engineer/references/context/CLAUDE.md, skills/prompt-engineer/references/correctness/CLAUDE.md, skills/prompt-engineer/references/reasoning/CLAUDE.md, skills/refactor/CLAUDE.md, skills/scripts/CLAUDE.md, skills/scripts/skills/CLAUDE.md, skills/scripts/skills/arxiv_to_md/CLAUDE.md, skills/scripts/skills/codebase_analysis/CLAUDE.md, skills/scripts/skills/decision_critic/CLAUDE.md, skills/scripts/skills/deepthink/CLAUDE.md, skills/scripts/skills/incoherence/CLAUDE.md, skills/scripts/skills/leon_writing_style/CLAUDE.md, skills/scripts/skills/lib/CLAUDE.md, skills/scripts/skills/lib/workflow/CLAUDE.md, skills/scripts/skills/lib/workflow/ast/CLAUDE.md, skills/scripts/skills/lib/workflow/prompts/CLAUDE.md, skills/scripts/skills/planner/CLAUDE.md, skills/scripts/skills/planner/architect/CLAUDE.md, skills/scripts/skills/planner/cli/CLAUDE.md, skills/scripts/skills/planner/developer/CLAUDE.md, skills/scripts/skills/planner/orchestrator/CLAUDE.md, skills/scripts/skills/planner/quality_reviewer/CLAUDE.md, skills/scripts/skills/planner/quality_reviewer/prompts/CLAUDE.md, skills/scripts/skills/planner/shared/CLAUDE.md, skills/scripts/skills/planner/shared/qr/CLAUDE.md, skills/scripts/skills/planner/technical_writer/CLAUDE.md, skills/scripts/skills/problem_analysis/CLAUDE.md, skills/scripts/skills/prompt_engineer/CLAUDE.md, skills/scripts/skills/refactor/CLAUDE.md, skills/scripts/tests/CLAUDE.md, skills/web-fetch/CLAUDE.md

**Requirements**:

- no CLAUDE.md exists below the repository root of claude-config
- root CLAUDE.md unchanged

**Acceptance Criteria**:

- find . -mindepth 2 -name CLAUDE.md -not -path ./.git/* prints nothing
- git diff --stat -- CLAUDE.md is empty
- cd skills/scripts && pytest tests/ -v passes

**Tests**:

- manual: find assertion in acceptance criteria; unit: full pytest run confirms no file-presence dependency

#### Code Intent

- **CI-M-005-001** `**/CLAUDE.md (every path in the M-005 files list; 62 files)::deletion of every subdirectory CLAUDE.md`: Scope: all 62 subdirectory CLAUDE.md paths enumerated in this milestone's files field (from .github/CLAUDE.md to skills/web-fetch/CLAUDE.md), each removed with git rm; the repository root CLAUDE.md is untouched; the two remaining subdirectory files, skills/doc-sync/CLAUDE.md and skills/doc-sync/references/CLAUDE.md, are deleted by M-004 with that directory, giving 64 deletions in total. No replacement file is created; the index content lives in memories written by a later main-session bootstrap (onboarding or codebase-analysis), outside this plan. (refs: DL-007)

#### Code Changes

**CC-M-005-001** (.github/CLAUDE.md) - implements CI-M-005-001

**Code:**

```diff
--- a/.github/CLAUDE.md
+++ /dev/null
@@ -1,9 +0,0 @@
-# .github/
-
-GitHub configuration and CI/CD workflows.
-
-## Subdirectories
-
-| Directory    | What                  | When to read                                |
-| ------------ | --------------------- | ------------------------------------------- |
-| `workflows/` | GitHub Actions CI/CD  | Adding CI jobs, debugging workflow failures |
--- a/.github/workflows/CLAUDE.md
+++ /dev/null
@@ -1,9 +0,0 @@
-# workflows/
-
-GitHub Actions workflow definitions.
-
-## Files
-
-| File              | What               | When to read                                   |
-| ----------------- | ------------------ | ---------------------------------------------- |
-| `skills-test.yml` | Skills L0-L2 tests | Debugging CI failures, modifying test pipeline |
--- a/agents/CLAUDE.md
+++ /dev/null
@@ -1,13 +0,0 @@
-# agents/
-
-Sub-agent definitions used by the planner and skill workflows.
-
-## Files
-
-| File                  | What                                            | When to read                                     |
-| --------------------- | ----------------------------------------------- | ------------------------------------------------ |
-| `architect.md`        | Plan design agent (fable)                       | Modifying planning behavior, plan design prompts |
-| `developer.md`        | Spec-to-code implementation agent (sonnet)      | Modifying implementation behavior, diff output   |
-| `debugger.md`         | Evidence-based root cause analysis agent        | Modifying debugging workflow                     |
-| `quality-reviewer.md` | Production risk and conformance review agent    | Modifying QR behavior, review criteria           |
-| `technical-writer.md` | LLM-optimized documentation agent               | Modifying doc generation, token budgets          |
--- a/conventions/CLAUDE.md
+++ /dev/null
@@ -1,22 +0,0 @@
-# conventions/
-
-Universal conventions for agents and skills.
-
-## Files
-
-| File                 | What                                               | When to read                                           |
-| -------------------- | -------------------------------------------------- | ------------------------------------------------------ |
-| `documentation.md`   | CLAUDE.md/README.md format specification           | Writing CLAUDE.md, creating README.md, doc-sync skill  |
-| `intent-markers.md`  | :PERF:/:UNSAFE:/:SCHEMA: marker spec               | Adding intent markers, QR validation of markers        |
-| `severity.md`        | MUST/SHOULD/COULD severity definitions             | Understanding QR severity, writing QR scripts          |
-| `structural.md`      | Code quality conventions, testing rules            | QR code review, planner decision audit                 |
-| `temporal.md`        | Timeless present rule for comments                 | TW/QR temporal contamination checks, writing comments  |
-| `diff-format.md`     | Unified diff spec for code changes                 | Writing code diffs, Developer/QR diff validation       |
-| `REGISTRY.yaml`      | Convention registry for get_convention()           | Adding conventions, debugging validate_conventions CI  |
-| `code-navigation.md` | Serena REPL policy, role rules, sub-agent grants, fallback | Reading or editing source files, modifying agent tools or Serena preambles |
-
-## Subdirectories
-
-| Directory       | What                                   | When to read                                                       |
-| --------------- | -------------------------------------- | ------------------------------------------------------------------ |
-| `code-quality/` | Baseline/split/drift quality checks    | Design, code review, refactoring, planning-time quality validation |
--- a/conventions/code-quality/CLAUDE.md
+++ /dev/null
@@ -1,30 +0,0 @@
-# code-quality/
-
-Code quality checks for LLM-assisted development, organized by cognitive mode.
-
-## Files
-
-| File                               | What                                               | When to read                                                     |
-| ---------------------------------- | -------------------------------------------------- | ---------------------------------------------------------------- |
-| `README.md`                        | Format rationale, integration, invisible knowledge | Understanding document format, modifying categories              |
-| `01-naming-and-types.md`           | Names and types expressing intent                  | Understanding naming, domain modeling, type design               |
-| `02-structure-and-composition.md`  | Code structure and composition                     | Understanding function composition, control flow, error handling |
-| `03-patterns-and-idioms.md`        | Idiomatic patterns                                 | Understanding expression patterns, modern idioms, dead code      |
-| `04-repetition-and-consistency.md` | DRY and consistency                                | Understanding duplication, validation, business rules            |
-| `05-documentation-and-tests.md`    | Documentation and tests                            | Understanding docs, tests, schema coherence                      |
-| `06-module-and-dependencies.md`    | Module boundaries                                  | Understanding module structure, architecture                     |
-| `07-cross-file-consistency.md`     | Cross-file consistency                             | Understanding interface, naming, error consistency               |
-| `08-codebase-patterns.md`          | Codebase-wide patterns                             | Understanding comprehension, abstraction opportunities           |
-
-## Applicability Quick Reference
-
-| Document                      | Design Review | Diff Review | Codebase Review | Refactor Design | Refactor Code |
-| ----------------------------- | :-----------: | :---------: | :-------------: | :-------------: | :-----------: |
-| 01-naming-and-types           |      Yes      |     Yes     |       Yes       |       Yes       |      Yes      |
-| 02-structure-and-composition  |      Yes      |     Yes     |       Yes       |       Yes       |      Yes      |
-| 03-patterns-and-idioms        |      No       |     Yes     |       Yes       |       No        |      Yes      |
-| 04-repetition-and-consistency |      No       |     Yes     |       Yes       |       No        |      Yes      |
-| 05-documentation-and-tests    |      No       |     Yes     |       Yes       |       No        |      Yes      |
-| 06-module-and-dependencies    |      Yes      |     No      |       Yes       |       Yes       |      Yes      |
-| 07-cross-file-consistency     |      Yes      |     No      |       Yes       |       Yes       |      Yes      |
-| 08-codebase-patterns          |      No       |     No      |       Yes       |       No        |      Yes      |
--- a/output-styles/CLAUDE.md
+++ /dev/null
@@ -1,9 +0,0 @@
-# output-styles/
-
-Claude Code output style definitions.
-
-## Files
-
-| File        | What                                          | When to read                     |
-| ----------- | --------------------------------------------- | -------------------------------- |
-| `direct.md` | Direct, fact-focused communication style      | Modifying response style         |
--- a/skills/CLAUDE.md
+++ /dev/null
@@ -1,37 +0,0 @@
-# skills/
-
-Script-based agent workflows with shared orchestration framework.
-
-## Files
-
-| File        | What                                                      | When to read                                        |
-| ----------- | --------------------------------------------------------- | --------------------------------------------------- |
-| `README.md` | File organization, prompt patterns, naming, anti-patterns | REQUIRED before modifying any Python file in `scripts/` |
-
-## Subdirectories
-
-| Directory            | What                                       | When to read                             |
-| -------------------- | ------------------------------------------ | ---------------------------------------- |
-| `scripts/`           | Python package root for all skill code    | Executing skills, debugging behavior     |
-| `planner/`           | Planning and execution workflows           | Creating implementation plans            |
-| `refactor/`          | Refactoring analysis across dimensions     | Technical debt review, code quality      |
-| `problem-analysis/`  | Structured problem decomposition           | Understanding complex issues             |
-| `decision-critic/`   | Decision stress-testing and critique       | Validating architectural choices         |
-| `deepthink/`         | Structured reasoning for open questions    | Analytical questions without frameworks  |
-| `codebase-analysis/` | Systematic codebase exploration            | Repository architecture review           |
-| `prompt-engineer/`   | Prompt optimization and engineering        | Improving agent prompts                  |
-| `incoherence/`       | Consistency detection                      | Finding spec/implementation mismatches   |
-| `doc-sync/`          | Documentation synchronization              | Syncing docs across repos                |
-| `arxiv-to-md/`       | arXiv paper to markdown conversion         | Converting papers for LLM consumption    |
-| `cc-history/`        | Claude Code conversation history analysis  | Querying past conversations, token usage |
-| `web-fetch/`         | Fetch web pages with trafilatura           | Reading any URL (WebFetch is disabled)   |
-
-## Script Invocation
-
-All Python skill scripts are invoked as modules from `scripts/`:
-
-<invoke working-dir=".claude/skills/scripts" cmd="python3 -m skills.<skill_name>.<module> --step 1" />
-
-Example:
-
-<invoke working-dir=".claude/skills/scripts" cmd="python3 -m skills.problem_analysis.analyze --step 1" />
--- a/skills/arxiv-to-md/CLAUDE.md
+++ /dev/null
@@ -1,23 +0,0 @@
-# arxiv-to-md/
-
-Convert arXiv papers to LLM-consumable markdown. IMMEDIATELY invoke the script
-when user provides an arXiv ID or URL. Do NOT explore first.
-
-## Files
-
-| File        | What                              | When to read                 |
-| ----------- | --------------------------------- | ---------------------------- |
-| `SKILL.md`  | Skill invocation                  | Using this skill             |
-| `README.md` | Architecture, invisible knowledge | Understanding design choices |
-
-Python code in `scripts/skills/arxiv_to_md/`:
-
-| File           | What                              |
-| -------------- | --------------------------------- |
-| `main.py`      | Orchestrator (discover, dispatch) |
-| `sub_agent.py` | Worker (single paper conversion)  |
-| `tex_utils.py` | TeX preprocessing utilities       |
-
-## Prerequisites
-
-- pandoc binary installed
--- a/skills/cc-history/CLAUDE.md
+++ /dev/null
@@ -1,17 +0,0 @@
-# cc-history/
-
-Reference documentation for analyzing Claude Code conversation history files.
-
-## Files
-
-| File      | What                                      | When to read                        |
-| --------- | ----------------------------------------- | ----------------------------------- |
-| `SKILL.md`  | Query patterns and command reference      | Analyzing conversation history      |
-| `README.md` | Design decisions and structural knowledge | Understanding format and trade-offs |
-
-## Related Directories
-
-| Directory                 | What                         | When to read                   |
-| ------------------------- | ---------------------------- | ------------------------------ |
-| `~/.claude/projects/`     | Conversation history storage | Querying actual history files  |
-| `~/.claude/settings.json` | Claude Code configuration    | Understanding project settings |
--- a/skills/codebase-analysis/CLAUDE.md
+++ /dev/null
@@ -1,12 +0,0 @@
-# codebase-analysis/
-
-Codebase exploration skill. IMMEDIATELY invoke the script -- do NOT explore first.
-
-## Files
-
-| File        | What             | When to read         |
-| ----------- | ---------------- | -------------------- |
-| `SKILL.md`  | Skill invocation | Using this skill     |
-| `README.md` | Architecture     | Understanding design |
-
-Python code: `scripts/skills/codebase_analysis/` (`analyze.py` orchestrator, `subagent.py` exploration)
--- a/skills/decision-critic/CLAUDE.md
+++ /dev/null
@@ -1,12 +0,0 @@
-# decision-critic/
-
-Decision stress-testing skill. IMMEDIATELY invoke the script -- do NOT analyze first.
-
-## Files
-
-| File        | What             | When to read         |
-| ----------- | ---------------- | -------------------- |
-| `SKILL.md`  | Skill invocation | Using this skill     |
-| `README.md` | Architecture     | Understanding design |
-
-Python code: `scripts/skills/decision_critic/decision_critic.py` (complete workflow)
--- a/skills/deepthink/CLAUDE.md
+++ /dev/null
@@ -1,14 +0,0 @@
-# deepthink/
-
-Structured reasoning skill for open-ended analytical questions. IMMEDIATELY
-invoke the script -- do NOT explore first.
-
-## Files
-
-| File        | What                                  | When to read               |
-| ----------- | ------------------------------------- | -------------------------- |
-| `SKILL.md`  | Skill invocation                      | Using this skill           |
-| `README.md` | Workflow, design rationale, citations | Understanding why it works |
-
-Python code: `scripts/skills/deepthink/think.py` (main), `subagent.py`
-(sub-agent workflow)
--- a/skills/incoherence/CLAUDE.md
+++ /dev/null
@@ -1,12 +0,0 @@
-# incoherence/
-
-Incoherence detection skill using parallel agents. IMMEDIATELY invoke the script -- do NOT explore first.
-
-## Files
-
-| File        | What                              | When to read               |
-| ----------- | --------------------------------- | -------------------------- |
-| `SKILL.md`  | Skill invocation                  | Using this skill           |
-| `README.md` | Architecture, invisible knowledge | Understanding skill design |
-
-Python code: `scripts/skills/incoherence/incoherence.py` (complete workflow)
--- a/skills/planner/CLAUDE.md
+++ /dev/null
@@ -1,31 +0,0 @@
-# planner/
-
-Planning and execution skill with quality review gates.
-
-## Files
-
-| File        | What                               | When to read                 |
-| ----------- | ---------------------------------- | ---------------------------- |
-| `SKILL.md`  | Skill activation and invocation    | Using the planner skill      |
-| `INTENT.md` | Authoritative design specification | Understanding system design  |
-| `README.md` | Architecture, workflows, rationale | Understanding planner design |
-
-## Subdirectories
-
-| Directory    | What                   | When to read                        |
-| ------------ | ---------------------- | ----------------------------------- |
-| `resources/` | Plan format, diff spec | Editing plan structure, diff format |
-
-Python code: `scripts/skills/planner/` (orchestrator/, architect/, developer/, technical_writer/, quality_reviewer/, cli/, shared/)
-
-## Universal Conventions
-
-Scripts reference these conventions from `.claude/conventions/`:
-
-| Convention          | When to read                                 |
-| ------------------- | -------------------------------------------- |
-| `documentation.md`  | Understanding CLAUDE.md/README.md format     |
-| `structural.md`     | Updating QR RULE 2 or planner decision audit |
-| `temporal.md`       | Updating TW/QR temporal contamination logic  |
-| `severity.md`       | Understanding QR severity levels             |
-| `intent-markers.md` | Understanding :PERF:/:UNSAFE: markers        |
--- a/skills/planner/resources/CLAUDE.md
+++ /dev/null
@@ -1,12 +0,0 @@
-# resources/
-
-Planner-specific templates injected by scripts at runtime.
-
-## Files
-
-| File                       | What                          | When to read                   |
-| -------------------------- | ----------------------------- | ------------------------------ |
-| `plan-format.md`           | Plan structure template       | Editing plan structure         |
-| `plan-json-schema.md`      | plan.json schema reference    | Modifying plan state schema    |
-| `explore-output-format.md` | XML schema for explore output | Modifying exploration workflow |
-| `README.md`                | Loading mechanism             | Understanding resource loading |
--- a/skills/problem-analysis/CLAUDE.md
+++ /dev/null
@@ -1,12 +0,0 @@
-# problem-analysis/
-
-Root cause identification skill. IMMEDIATELY invoke the script -- do NOT explore first.
-
-## Files
-
-| File        | What                                  | When to read               |
-| ----------- | ------------------------------------- | -------------------------- |
-| `SKILL.md`  | Skill invocation, phases, principles  | Using this skill           |
-| `README.md` | Design rationale, invisible knowledge | Understanding why it works |
-
-Python code: `scripts/skills/problem_analysis/analyze.py`
--- a/skills/prompt-engineer/CLAUDE.md
+++ /dev/null
@@ -1,17 +0,0 @@
-# prompt-engineer/
-
-Prompt optimization skill. IMMEDIATELY invoke the script -- do NOT explore or analyze first.
-
-## Files
-
-| File        | What             | When to read         |
-| ----------- | ---------------- | -------------------- |
-| `SKILL.md`  | Skill invocation | Using this skill     |
-| `README.md` | Architecture     | Understanding design |
-
-## Subdirectories
-
-| Directory     | What                          | When to read                |
-| ------------- | ----------------------------- | --------------------------- |
-| `papers/`     | Source papers by category     | Verifying technique origins |
-| `references/` | Prompt engineering techniques | Script instructs            |
--- a/skills/prompt-engineer/papers/CLAUDE.md
+++ /dev/null
@@ -1,21 +0,0 @@
-# papers/
-
-Source papers organized by problem type (what they solve, not how they execute).
-
-## Files
-
-| File                       | What                             | When to read                    |
-| -------------------------- | -------------------------------- | ------------------------------- |
-| `README.md`                | Taxonomy and navigation          | Classifying papers, finding fit |
-| `CATEGORY_DESCRIPTIONS.md` | Category definitions for sorting | Classifying new papers          |
-| `.gitattributes`           | LFS config                       | Never                           |
-
-## Subdirectories
-
-| Directory      | What                                         | When to read                              |
-| -------------- | -------------------------------------------- | ----------------------------------------- |
-| `reasoning/`   | Problem decomposition and reasoning traces   | Model can't handle complexity             |
-| `correctness/` | Sampling, verification, refinement           | Model gives wrong or inconsistent answers |
-| `context/`     | Reframing and augmentation                   | Context is noisy or missing information   |
-| `efficiency/`  | Reduce token usage, latency, cost            | Output too verbose, inference too slow    |
-| `structure/`   | Constrain output format (code, JSON, tables) | Need specific output format               |
--- a/skills/prompt-engineer/papers/context/CLAUDE.md
+++ /dev/null
@@ -1,10 +0,0 @@
-# context/
-
-Papers for when input context is too long, noisy, missing information, or poorly framed.
-
-## Subdirectories
-
-| Directory       | What                                     | When to read                         |
-| --------------- | ---------------------------------------- | ------------------------------------ |
-| `reframing/`    | Restructure context for better attention | Context is noisy, poorly framed      |
-| `augmentation/` | Retrieve and inject missing information  | Model lacks knowledge to reason with |
--- a/skills/prompt-engineer/papers/context/augmentation/CLAUDE.md
+++ /dev/null
@@ -1,5 +0,0 @@
-# augmentation/
-
-Papers on retrieving and injecting missing information. 6 papers.
-
-Files named by date and title (e.g., `2022-09-28 Generated Knowledge Prompting...`).
--- a/skills/prompt-engineer/papers/context/reframing/CLAUDE.md
+++ /dev/null
@@ -1,7 +0,0 @@
-# reframing/
-
-Papers on restructuring context for better attention. 18 papers.
-
-Files named by date and title (e.g., `2024-04-18 Rephrase and Respond...`).
-
-Also contains `claude-prompt-engineering.md` (Anthropic's official prompting guide, not a dated paper).
--- a/skills/prompt-engineer/papers/correctness/CLAUDE.md
+++ /dev/null
@@ -1,11 +0,0 @@
-# correctness/
-
-Papers for when model produces errors, inconsistent answers, or unverified claims.
-
-## Subdirectories
-
-| Directory       | What                                    | When to read                       |
-| --------------- | --------------------------------------- | ---------------------------------- |
-| `sampling/`     | Generate multiple candidates, aggregate | Model gives inconsistent answers   |
-| `verification/` | Explicit checking steps catch errors    | Model produces unverified claims   |
-| `refinement/`   | Feedback loops improve output           | Output needs iterative improvement |
--- a/skills/prompt-engineer/papers/correctness/refinement/CLAUDE.md
+++ /dev/null
@@ -1,5 +0,0 @@
-# refinement/
-
-Papers on feedback loops that improve output. 6 papers.
-
-Files named by date and title (e.g., `2024-10-01 Iteration of Thought...`).
--- a/skills/prompt-engineer/papers/correctness/sampling/CLAUDE.md
+++ /dev/null
@@ -1,5 +0,0 @@
-# sampling/
-
-Papers on generating multiple candidates and aggregating. 21 papers.
-
-Files named by date and title (e.g., `2023-03-07 Self-Consistency Improves Chain of Thought...`).
--- a/skills/prompt-engineer/papers/correctness/verification/CLAUDE.md
+++ /dev/null
@@ -1,5 +0,0 @@
-# verification/
-
-Papers on explicit checking steps that catch errors. 20 papers.
-
-Files named by date and title (e.g., `2023-09-25 Chain-of-Verification Reduces Hallucination...`).
--- a/skills/prompt-engineer/papers/efficiency/CLAUDE.md
+++ /dev/null
@@ -1,5 +0,0 @@
-# efficiency/
-
-Papers on reducing token usage, latency, and cost. 15 papers.
-
-Files named by date and title (e.g., `2025-03-03 Chain of Draft...`).
--- a/skills/prompt-engineer/papers/reasoning/CLAUDE.md
+++ /dev/null
@@ -1,10 +0,0 @@
-# reasoning/
-
-Papers for when model fails to work through complex problems systematically.
-
-## Subdirectories
-
-| Directory        | What                             | When to read                             |
-| ---------------- | -------------------------------- | ---------------------------------------- |
-| `decomposition/` | Break problems into sub-problems | Model can't handle multi-step complexity |
-| `elicitation/`   | Draw out step-by-step reasoning  | Model skips steps, doesn't show work     |
--- a/skills/prompt-engineer/papers/reasoning/decomposition/CLAUDE.md
+++ /dev/null
@@ -1,5 +0,0 @@
-# decomposition/
-
-Papers on breaking complex problems into sub-problems. 25 papers.
-
-Files named by date and title (e.g., `2023-04-16 Least-to-Most Prompting...`).
--- a/skills/prompt-engineer/papers/reasoning/elicitation/CLAUDE.md
+++ /dev/null
@@ -1,5 +0,0 @@
-# elicitation/
-
-Papers on drawing out step-by-step reasoning. 18 papers.
-
-Files named by date and title (e.g., `2023-01-29 Large Language Models are Zero-Shot Reasoners...`).
--- a/skills/prompt-engineer/papers/structure/CLAUDE.md
+++ /dev/null
@@ -1,7 +0,0 @@
-# structure/
-
-Papers on constraining output format (code, JSON, tables). 10 papers.
-
-Files named by date and title (e.g., `2023-10-23 Program of Thoughts Prompting...`).
-
-Also contains `claude-prompt-engineering.md` (Anthropic's official prompting guide, not a dated paper).
--- a/skills/prompt-engineer/references/CLAUDE.md
+++ /dev/null
@@ -1,19 +0,0 @@
-# references/
-
-Research-backed prompt engineering technique references, organized by problem type.
-
-## Files
-
-| File            | What                                  | When to read                            |
-| --------------- | ------------------------------------- | --------------------------------------- |
-| `README.md`     | Decision tree and navigation guide    | Selecting which reference to read       |
-| `efficiency.md` | Token reduction, latency optimization | Output too verbose, inference too slow  |
-| `structure.md`  | Output format constraints             | Need code, JSON, tables, or constrained |
-
-## Subdirectories
-
-| Directory      | What                                  | When to read                              |
-| -------------- | ------------------------------------- | ----------------------------------------- |
-| `reasoning/`   | Decomposition and elicitation         | Model can't reason through complexity     |
-| `correctness/` | Sampling, verification, refinement    | Model gives wrong or inconsistent answers |
-| `context/`     | Reframing and augmentation techniques | Context is noisy or missing information   |
--- a/skills/prompt-engineer/references/context/CLAUDE.md
+++ /dev/null
@@ -1,10 +0,0 @@
-# context/
-
-Synthesized guidance for context problems.
-
-## Files
-
-| File              | What                             | When to read                         |
-| ----------------- | -------------------------------- | ------------------------------------ |
-| `reframing.md`    | Context restructuring techniques | Context is noisy, poorly framed      |
-| `augmentation.md` | Knowledge injection techniques   | Model lacks knowledge to reason with |
--- a/skills/prompt-engineer/references/correctness/CLAUDE.md
+++ /dev/null
@@ -1,11 +0,0 @@
-# correctness/
-
-Synthesized guidance for correctness problems.
-
-## Files
-
-| File              | What                         | When to read                       |
-| ----------------- | ---------------------------- | ---------------------------------- |
-| `sampling.md`     | Multi-sample aggregation     | Model gives inconsistent answers   |
-| `verification.md` | Explicit checking techniques | Model produces unverified claims   |
-| `refinement.md`   | Iterative improvement loops  | Output needs iterative improvement |
--- a/skills/prompt-engineer/references/reasoning/CLAUDE.md
+++ /dev/null
@@ -1,10 +0,0 @@
-# reasoning/
-
-Synthesized guidance for reasoning problems.
-
-## Files
-
-| File               | What                             | When to read                             |
-| ------------------ | -------------------------------- | ---------------------------------------- |
-| `decomposition.md` | Problem decomposition techniques | Model can't handle multi-step complexity |
-| `elicitation.md`   | Reasoning trace elicitation      | Model skips steps, doesn't show work     |
--- a/skills/refactor/CLAUDE.md
+++ /dev/null
@@ -1,10 +0,0 @@
-# refactor/
-
-Refactoring analysis skill across multiple dimensions.
-
-## Files
-
-| File        | What                           | When to read               |
-| ----------- | ------------------------------ | -------------------------- |
-| `SKILL.md`  | Skill invocation and usage     | Using this skill           |
-| `README.md` | Architecture, design decisions | Understanding skill design |
--- a/skills/scripts/CLAUDE.md
+++ /dev/null
@@ -1,23 +0,0 @@
-# scripts/
-
-Python package root for all skill workflow code.
-
-## Files
-
-| File                      | What                                              | When to read                            |
-| ------------------------- | ------------------------------------------------- | --------------------------------------- |
-| `pytest.ini`              | Pytest config (pythonpath, testpaths)             | Debugging test discovery                |
-| `validate_conventions.py` | CI check: get_convention() calls vs REGISTRY.yaml | Adding conventions, debugging CI        |
-
-## Subdirectories
-
-| Directory | What                                   | When to read                             |
-| --------- | -------------------------------------- | ---------------------------------------- |
-| `skills/` | Skill workflow modules and shared lib  | Modifying skill behavior                 |
-| `tests/`  | Pytest suite for workflow framework    | Adding tests, debugging test failures    |
-
-## Test
-
-```bash
-pytest tests/ -v
-```
--- a/skills/scripts/skills/CLAUDE.md
+++ /dev/null
@@ -1,26 +0,0 @@
-# skills/ (Python package)
-
-Skill workflow modules, one package per skill, invoked as `python3 -m skills.<skill_name>.<module>`.
-
-## Files
-
-| File          | What           | When to read |
-| ------------- | -------------- | ------------ |
-| `__init__.py` | Package marker | -            |
-
-## Subdirectories
-
-| Directory             | What                                       | When to read                              |
-| --------------------- | ------------------------------------------ | ----------------------------------------- |
-| `lib/`                | Shared utilities and workflow framework    | Adding skills, modifying step handling    |
-| `planner/`            | Planning/execution workflows with QR gates | Modifying planner, executor, QR logic     |
-| `arxiv_to_md/`        | arXiv paper to markdown conversion         | Debugging paper conversion                |
-| `codebase_analysis/`  | Codebase exploration workflow              | Debugging exploration steps               |
-| `decision_critic/`    | Decision stress-testing workflow           | Debugging critique steps                  |
-| `deepthink/`          | Structured reasoning workflow              | Debugging think/subagent steps            |
-| `doc_sync/`           | Empty package marker only (no script)      | - (skill is prompt-only; see skills/doc-sync/) |
-| `incoherence/`        | Incoherence detection workflow             | Debugging detection steps                 |
-| `leon_writing_style/` | Style-compliance writing workflow          | Debugging writing style steps             |
-| `problem_analysis/`   | Root cause analysis workflow               | Debugging analysis steps                  |
-| `prompt_engineer/`    | Prompt optimization workflow               | Debugging optimization steps              |
-| `refactor/`           | Refactoring analysis workflow              | Debugging dispatch/triage/cluster steps   |
--- a/skills/scripts/skills/arxiv_to_md/CLAUDE.md
+++ /dev/null
@@ -1,12 +0,0 @@
-# arxiv_to_md/
-
-Python workflow scripts for the arxiv-to-md skill.
-
-## Files
-
-| File           | What                                           | When to read                              |
-| -------------- | ---------------------------------------------- | ----------------------------------------- |
-| `main.py`      | Orchestrator: parse input, dispatch sub-agents | Debugging discovery/dispatch/renaming     |
-| `sub_agent.py` | Worker: convert a single arXiv paper           | Debugging single-paper conversion         |
-| `tex_utils.py` | Pure Python TeX preprocessing utilities        | Debugging TeX cleanup before pandoc       |
-| `__init__.py`  | Package marker                                 | -                                         |
--- a/skills/scripts/skills/codebase_analysis/CLAUDE.md
+++ /dev/null
@@ -1,11 +0,0 @@
-# codebase_analysis/
-
-Python workflow scripts for the codebase-analysis skill.
-
-## Files
-
-| File          | What                                    | When to read                       |
-| ------------- | --------------------------------------- | ---------------------------------- |
-| `analyze.py`  | Orchestrator workflow                   | Debugging analysis step flow       |
-| `subagent.py` | Sub-agent exploration workflow          | Debugging parallel exploration     |
-| `__init__.py` | Package marker                          | -                                  |
--- a/skills/scripts/skills/decision_critic/CLAUDE.md
+++ /dev/null
@@ -1,10 +0,0 @@
-# decision_critic/
-
-Python workflow scripts for the decision-critic skill.
-
-## Files
-
-| File                 | What                       | When to read                  |
-| -------------------- | -------------------------- | ----------------------------- |
-| `decision_critic.py` | Complete critique workflow | Debugging critique step flow  |
-| `__init__.py`        | Package marker             | -                             |
--- a/skills/scripts/skills/deepthink/CLAUDE.md
+++ /dev/null
@@ -1,11 +0,0 @@
-# deepthink/
-
-Python workflow scripts for the deepthink skill.
-
-## Files
-
-| File          | What                                     | When to read                        |
-| ------------- | ---------------------------------------- | ----------------------------------- |
-| `think.py`    | Main workflow (quick/full mode routing)  | Debugging mode detection, synthesis |
-| `subagent.py` | Sub-agent perspective workflow           | Debugging parallel perspectives     |
-| `__init__.py` | Package marker                           | -                                   |
--- a/skills/scripts/skills/incoherence/CLAUDE.md
+++ /dev/null
@@ -1,10 +0,0 @@
-# incoherence/
-
-Python workflow scripts for the incoherence skill.
-
-## Files
-
-| File             | What                        | When to read                  |
-| ---------------- | --------------------------- | ----------------------------- |
-| `incoherence.py` | Complete detection workflow | Debugging detection step flow |
-| `__init__.py`    | Package marker              | -                             |
--- a/skills/scripts/skills/leon_writing_style/CLAUDE.md
+++ /dev/null
@@ -1,10 +0,0 @@
-# leon_writing_style/
-
-Python workflow scripts for style-compliant content generation.
-
-## Files
-
-| File               | What                                                  | When to read                  |
-| ------------------ | ----------------------------------------------------- | ----------------------------- |
-| `writing_style.py` | Multi-turn prompt injection for style compliance      | Debugging writing style steps |
-| `__init__.py`      | Package marker                                        | -                             |
--- a/skills/scripts/skills/lib/CLAUDE.md
+++ /dev/null
@@ -1,17 +0,0 @@
-# lib/
-
-Shared utilities and workflow framework for skills.
-
-## Files
-
-| File             | What                                | When to read                                        |
-| ---------------- | ----------------------------------- | --------------------------------------------------- |
-| `__init__.py`    | Package marker                      | -                                                   |
-| `conventions.py` | Code convention loading for prompts | Adding convention references, modifying prompt text |
-| `io.py`          | File I/O utilities                  | Reading/writing files in skills                     |
-
-## Subdirectories
-
-| Directory   | What                             | When to read                                                 |
-| ----------- | -------------------------------- | ------------------------------------------------------------ |
-| `workflow/` | Workflow orchestration framework | Adding skills, modifying step handling, testing registration |
--- a/skills/scripts/skills/lib/workflow/CLAUDE.md
+++ /dev/null
@@ -1,30 +0,0 @@
-# workflow/
-
-Workflow orchestration framework: metadata types, discovery, and prompt/output generation.
-
-## Files
-
-| File              | What                                      | When to read                                                         |
-| ----------------- | ----------------------------------------- | -------------------------------------------------------------------- |
-| `README.md`       | Execution model, architecture, decisions  | Understanding framework design, prompt layers                        |
-| `core.py`         | Workflow, StepDef, Arg (metadata only)    | Defining new skills, workflow structure                              |
-| `discovery.py`    | Workflow discovery via importlib scanning | Understanding pull-based discovery, troubleshooting                  |
-| `cli.py`          | CLI helpers for workflow entry points     | Adding CLI arguments, step output helpers, Serena REPL preamble injection, read/edit preamble selection |
-| `constants.py`    | Shared constants, QR constants re-exports | Adding new constants                                                 |
-| `types.py`        | Domain types: Dispatch, AgentRole, etc.   | QR gates, sub-agent dispatch, test domains                           |
-| `quality_docs.py` | Content extraction from code quality docs | Modifying quality doc parsing                                        |
-| `__init__.py`     | Public API exports                        | Importing workflow types                                             |
-
-## Subdirectories
-
-| Directory     | What                                              | When to read                              |
-| ------------- | ------------------------------------------------- | ----------------------------------------- |
-| `prompts/`    | Plain-text prompt building blocks (current)       | Building step output, dispatch prompts    |
-| `ast/`        | AST nodes, builder, renderer (older XML layer)    | Maintaining skills still using XML output |
-
-## Test
-
-```bash
-pytest tests/ -v
-pytest tests/ -k deepthink -v
-```
--- a/skills/scripts/skills/lib/workflow/ast/CLAUDE.md
+++ /dev/null
@@ -1,15 +0,0 @@
-# ast/
-
-AST module for workflow XML generation.
-
-## Files
-
-| File                   | What                                                          | When to read                    |
-| ---------------------- | ------------------------------------------------------------- | ------------------------------- |
-| `README.md`            | Architecture, usage examples, node inventory, decisions       | Constructing/rendering AST output |
-| `nodes.py`             | Node types (Text, Code, Element, FileContent, StepHeader, CurrentAction, InvokeAfter) | Understanding node structure |
-| `builder.py`           | Fluent builder API (`W.el()`)                                 | Constructing AST nodes          |
-| `renderer.py`          | XMLRenderer, render(), step header/action/invoke renderers    | Rendering AST to XML output     |
-| `dispatch.py`          | Dispatch node types (Subagent, Template, Roster)              | Subagent orchestration patterns |
-| `dispatch_renderer.py` | Render functions for dispatch nodes                           | Rendering dispatch XML          |
-| `__init__.py`          | Public API exports                                            | Importing AST types             |
--- a/skills/scripts/skills/lib/workflow/prompts/CLAUDE.md
+++ /dev/null
@@ -1,13 +0,0 @@
-# prompts/
-
-Plain-text prompt building blocks for workflows (f-string composition; no XML, no AST).
-
-## Files
-
-| File          | What                                                  | When to read                                         |
-| ------------- | ----------------------------------------------------- | ----------------------------------------------------- |
-| `step.py`     | format_step(): sole step output assembler             | Modifying step output, invoke_after                 |
-| `subagent.py` | Dispatch prompt building blocks (3 dispatch patterns) | Modifying sub-agent dispatch prompts                |
-| `file.py`     | File content embedding (4-backtick fences)            | Embedding file content in prompts                   |
-| `__init__.py` | Package exports                                       | Importing prompt helpers                            |
-| `serena.py`   | Serena REPL policy constants, role clauses and preambles | Changing sub-agent Serena policy, facade-method vocabulary, role clauses |
--- a/skills/scripts/skills/planner/CLAUDE.md
+++ /dev/null
@@ -1,22 +0,0 @@
-# planner/
-
-Planning and execution workflows with QR gates, TW passes, and Dev execution.
-
-## Files
-
-| File          | What                                                | When to read                                     |
-| ------------- | --------------------------------------------------- | ------------------------------------------------ |
-| `README.md`   | Architecture, state file schemas, QR verdict transitions, plan handoff, fix-mode file scope, invariants | Understanding planner architecture, state files, QR workflows, verdict rules, handoff, scope |
-| `__init__.py` | Package marker                                      | -                                                |
-
-## Subdirectories
-
-| Directory           | What                                       | When to read                               |
-| ------------------- | ------------------------------------------ | ------------------------------------------ |
-| `orchestrator/`     | Main workflows (planner, executor)         | Creating/executing plans                   |
-| `architect/`        | Plan design sub-agent scripts              | Understanding planning workflow            |
-| `developer/`        | Code filling and implementation scripts    | Dev execution, diff creation               |
-| `technical_writer/` | Documentation generation scripts           | TW passes, temporal cleanup                |
-| `quality_reviewer/` | Per-phase QR decompose/verify scripts      | QR logic, validation, understanding gates  |
-| `cli/`              | plan.json and QR state manipulation CLIs, verdict transition check, plan handoff commands | Debugging state mutations, CAS versioning, verdict rules, handoff |
-| `shared/`           | Schemas, constraints, gates, routing, QR types, plan scope, provenance header | Modifying schemas, gate logic, routing, fix-mode scope, plan.md provenance |
--- a/skills/scripts/skills/planner/architect/CLAUDE.md
+++ /dev/null
@@ -1,12 +0,0 @@
-# architect/
-
-Architect sub-agent scripts for the plan design phase.
-
-## Files
-
-| File                     | What                                       | When to read                        |
-| ------------------------ | ------------------------------------------ | ----------------------------------- |
-| `plan_design.py`         | Router: dispatches to execute or fix       | Debugging plan design routing       |
-| `plan_design_execute.py` | First-time plan creation workflow          | Modifying plan design steps         |
-| `plan_design_qr_fix.py`  | Targeted repair workflow after QR failures | Modifying QR fix behavior           |
-| `__init__.py`            | Package marker                             | -                                   |
--- a/skills/scripts/skills/planner/cli/CLAUDE.md
+++ /dev/null
@@ -1,15 +0,0 @@
-# cli/
-
-CLI package for plan.json and QR state manipulation.
-
-## Files
-
-| File               | What                                              | When to read                          |
-| ------------------ | ------------------------------------------------- | ------------------------------------- |
-| `plan.py`          | Entrypoint for plan.json with CAS versioning      | Debugging plan state mutations        |
-| `plan_commands.py` | Plan manipulation commands as plain functions; `translate` prepends the provenance header to plan.md | Adding/modifying plan commands, plan.md output |
-| `qr.py`            | Atomic QR state mutation with file locking; iteration-stamped verdict transition error to CLI exit mapping (PASS->FAIL always, FAIL->PASS only in a later iteration) | Debugging QR state mutations, update-item rejections |
-| `qr_commands.py`   | QR state manipulation commands as plain functions; iteration-stamped verdict transition check (PASS->FAIL always, FAIL->PASS only in a later iteration) | Adding/modifying QR commands, changing verdict rules |
-| `dispatch.py`      | Generic batch RPC dispatch via introspection      | Modifying command dispatch            |
-| `output.py`        | Shared output formatting for state mutation CLIs  | Modifying CLI output format           |
-| `__init__.py`      | Package marker                                    | -                                     |
--- a/skills/scripts/skills/planner/developer/CLAUDE.md
+++ /dev/null
@@ -1,15 +0,0 @@
-# developer/
-
-Developer sub-agent scripts for plan code filling and implementation.
-
-## Files
-
-| File                        | What                                        | When to read                       |
-| --------------------------- | ------------------------------------------- | ---------------------------------- |
-| `plan_code.py`              | Router: dispatches to execute or fix        | Debugging plan code routing        |
-| `plan_code_execute.py`      | First-time code filling workflow            | Modifying plan code steps          |
-| `plan_code_qr_fix.py`       | Targeted repair after plan-code QR failures | Modifying plan code QR fixes       |
-| `exec_implement.py`         | Router: dispatches to execute or fix        | Debugging implementation routing   |
-| `exec_implement_execute.py` | Wave-aware implementation workflow          | Modifying implementation steps     |
-| `exec_implement_qr_fix.py`  | Targeted repair after impl-code QR failures; plan file scope listing, git-status scope check | Modifying impl QR fixes, fix-mode scope check |
-| `__init__.py`               | Package marker                              | -                                  |
--- a/skills/scripts/skills/planner/orchestrator/CLAUDE.md
+++ /dev/null
@@ -1,11 +0,0 @@
-# orchestrator/
-
-Main planner and executor workflows that drive all phases.
-
-## Files
-
-| File          | What                                     | When to read                              |
-| ------------- | ---------------------------------------- | ----------------------------------------- |
-| `planner.py`  | Plan creation workflow (phases, QR gates); terminal pass renders plan.md with provenance header and prints the DELIVER block | Modifying planning flow, gate routing, plan delivery |
-| `executor.py` | Plan execution workflow (milestones); `--plan-file` resolves plan.json/context.json into STATE_DIR | Modifying execution flow, milestone loop, state resolution |
-| `__init__.py` | Package marker                            | -                                        |
--- a/skills/scripts/skills/planner/quality_reviewer/CLAUDE.md
+++ /dev/null
@@ -1,28 +0,0 @@
-# quality_reviewer/
-
-Quality Review scripts: per-phase decompose/verify pairs plus reconciliation.
-
-## Files
-
-| File                         | What                                           | When to read                              |
-| ---------------------------- | ---------------------------------------------- | ----------------------------------------- |
-| `README.md`                  | QR architecture, QA integration, decisions     | Understanding QR workflow, state tracking |
-| `qr_verify_base.py`          | Base class for QR verify scripts; confirm step, summary step verdict block, late-evidence downgrade instruction | Modifying shared verify behavior, verdict output format |
-| `plan_design_qr_decompose.py`| QR decomposition for plan-design phase         | Modifying plan design review items        |
-| `plan_design_qr_verify.py`   | QR verification for plan-design phase          | Modifying plan design verification        |
-| `plan_code_qr_decompose.py`  | QR decomposition for plan-code phase           | Modifying plan code review items          |
-| `plan_code_qr_verify.py`     | QR verification for plan-code phase            | Modifying plan code verification          |
-| `plan_docs_qr_decompose.py`  | QR decomposition for plan-docs phase           | Modifying plan docs review items          |
-| `plan_docs_qr_verify.py`     | QR verification for plan-docs phase            | Modifying plan docs verification          |
-| `impl_code_qr_decompose.py`  | QR decomposition for impl-code phase           | Modifying impl code review items          |
-| `impl_code_qr_verify.py`     | QR verification for impl-code phase            | Modifying impl code verification          |
-| `impl_docs_qr_decompose.py`  | QR decomposition for impl-docs phase           | Modifying impl docs review items          |
-| `impl_docs_qr_verify.py`     | QR verification for impl-docs phase            | Modifying impl docs verification          |
-| `exec_reconcile.py`          | Plan vs implementation reconciliation          | Modifying reconciliation logic            |
-| `__init__.py`                | Package marker                                 | -                                         |
-
-## Subdirectories
-
-| Directory  | What                                     | When to read                            |
-| ---------- | ---------------------------------------- | --------------------------------------- |
-| `prompts/` | Shared decomposition prompts and utils; step 1 run-to-completion text | Modifying decomposition prompt assembly |
--- a/skills/scripts/skills/planner/quality_reviewer/prompts/CLAUDE.md
+++ /dev/null
@@ -1,10 +0,0 @@
-# prompts/
-
-Shared prompts and utilities for QR decomposition scripts.
-
-## Files
-
-| File           | What                                        | When to read                            |
-| -------------- | ------------------------------------------- | --------------------------------------- |
-| `decompose.py` | Shared utilities for QR decomposition; step 1 run-to-completion text | Modifying decomposition prompt assembly |
-| `__init__.py`  | Package exports                             | -                                       |
--- a/skills/scripts/skills/planner/shared/CLAUDE.md
+++ /dev/null
@@ -1,27 +0,0 @@
-# shared/
-
-Shared resources, schemas, and utilities for planner scripts.
-
-## Files
-
-| File                    | What                                                  | When to read                                |
-| ----------------------- | ----------------------------------------------------- | ------------------------------------------- |
-| `schema.py`             | Pydantic schemas for state files, validate_state(); QRItem carries the per-verdict iteration stamp | Modifying plan.json schema, state validation |
-| `steps.py`              | Orchestrator step factories (work/decompose/verify/route); decompose dispatch text, verify walkthrough ordering | Modifying QR block behavior in planner/executor |
-| `constraints.py`        | Reusable constraint strings for orchestration prompts | Building planner/executor prompts           |
-| `gates.py`              | Unified gate output builder (build_gate_output)       | Modifying QR gate logic                     |
-| `builders.py`           | Shared string builders for planner output             | Modifying prompt/output assembly            |
-| `constants.py`          | Workflow step configuration constants, decompose step-count facts | Changing step counts, phase config          |
-| `plan_scope.py`         | Per-milestone file scope from plan.json; scope-check delta report (`python3 -m skills.planner.shared.plan_scope`) | Changing fix-mode scope guidance, debugging out-of-scope edits |
-| `provenance.py`         | Render/parse of the plan.md provenance header; sidecar file names | Changing plan.md handoff, executor state resolution |
-| `domain.py`             | Domain types for the planner skill                    | Adding planner domain types                 |
-| `resources.py`          | Resource loading for planner scripts; render_context_or_notice (context.json block or absent-file notice) | Modifying template/resource injection, context.json rendering |
-| `routing.py`            | Centralized routing logic for work phases             | Modifying phase routing                     |
-| `temporal_detection.py` | Temporal contamination detection criteria             | Modifying TW/QR temporal checks             |
-| `__init__.py`           | Package marker                                        | -                                           |
-
-## Subdirectories
-
-| Directory | What                                | When to read                          |
-| --------- | ----------------------------------- | ------------------------------------- |
-| `qr/`     | QR domain types, phases, CLI utils  | Modifying QR phases, item tracking    |
--- a/skills/scripts/skills/planner/shared/qr/CLAUDE.md
+++ /dev/null
@@ -1,14 +0,0 @@
-# qr/
-
-QR (Quality Review) domain types and utilities shared across QR scripts.
-
-## Files
-
-| File           | What                                             | When to read                          |
-| -------------- | ------------------------------------------------ | ------------------------------------- |
-| `phases.py`    | Single source of truth for QR phase configs      | Adding QR phases, changing phase config |
-| `types.py`     | QR domain types                                  | Modifying QR item/state types         |
-| `constants.py` | QR workflow constants and routing configuration  | Changing QR limits, routing           |
-| `cli.py`       | CLI utilities for QR workflows                   | Modifying QR CLI behavior             |
-| `utils.py`     | State utilities for item verification and fixes; `increment_qr_iteration` with iteration stamp backfill | Debugging item-level QR state, iteration increments |
-| `__init__.py`  | Package exports                                  | Importing QR types                    |
--- a/skills/scripts/skills/planner/technical_writer/CLAUDE.md
+++ /dev/null
@@ -1,15 +0,0 @@
-# technical_writer/
-
-Technical writer sub-agent scripts for plan and implementation documentation phases.
-
-## Files
-
-| File                   | What                                        | When to read                     |
-| ---------------------- | ------------------------------------------- | -------------------------------- |
-| `plan_docs.py`         | Router: dispatches to execute or fix        | Debugging plan docs routing      |
-| `plan_docs_execute.py` | First-time documentation workflow           | Modifying plan docs steps        |
-| `plan_docs_qr_fix.py`  | Targeted repair after plan-docs QR failures | Modifying plan docs QR fixes     |
-| `exec_docs.py`         | Router: dispatches to execute or fix        | Debugging impl docs routing      |
-| `exec_docs_execute.py` | Post-implementation documentation workflow  | Modifying impl docs steps        |
-| `exec_docs_qr_fix.py`  | Targeted repair after impl-docs QR failures; shows PLAN FILE SCOPE with documentation companions and the git-status scope check | Modifying impl docs QR fixes, fix-mode scope check |
-| `__init__.py`          | Package marker                              | -                                |
--- a/skills/scripts/skills/problem_analysis/CLAUDE.md
+++ /dev/null
@@ -1,10 +0,0 @@
-# problem_analysis/
-
-Python workflow scripts for the problem-analysis skill.
-
-## Files
-
-| File          | What                       | When to read                  |
-| ------------- | -------------------------- | ----------------------------- |
-| `analyze.py`  | Complete analysis workflow | Debugging analysis step flow  |
-| `__init__.py` | Package marker             | -                             |
--- a/skills/scripts/skills/prompt_engineer/CLAUDE.md
+++ /dev/null
@@ -1,10 +0,0 @@
-# prompt_engineer/
-
-Python workflow scripts for the prompt-engineer skill.
-
-## Files
-
-| File          | What                           | When to read                      |
-| ------------- | ------------------------------ | --------------------------------- |
-| `optimize.py` | Complete optimization workflow | Debugging optimization step flow  |
-| `__init__.py` | Package marker                 | -                                 |
--- a/skills/scripts/skills/refactor/CLAUDE.md
+++ /dev/null
@@ -1,17 +0,0 @@
-# refactor/
-
-Python workflow scripts for the refactor skill.
-
-## Files
-
-| File          | What                                    | When to read                                    |
-| ------------- | --------------------------------------- | ----------------------------------------------- |
-| `refactor.py` | Main 5-step orchestrator                | Debugging dispatch/triage/cluster/contextualize |
-| `explore.py`  | Per-category 5-step smell detection     | Debugging domain context/pattern/search steps   |
-
-## Related
-
-| Path                        | What                            | When to read                   |
-| --------------------------- | ------------------------------- | ------------------------------ |
-| `skills/refactor/`          | Skill definition and design doc | Understanding overall workflow |
-| `conventions/code-quality/` | Smell category definitions      | Adding/modifying categories    |
--- a/skills/scripts/tests/CLAUDE.md
+++ /dev/null
@@ -1,40 +0,0 @@
-# tests/
-
-Test suite for skills workflow framework.
-
-## Files
-
-| File                         | What                                                 | When to read                                                       |
-| ---------------------------- | ----------------------------------------------------- | ------------------------------------------------------------------ |
-| `README.md`                  | Test framework architecture, design decisions        | Understanding test design, modifying tests                         |
-| `conftest.py`                | Pytest configuration, fixtures, shared utilities     | Modifying test setup, adding fixtures                              |
-| `test_workflow_import.py`    | Skill module import tests                            | Debugging import failures                                          |
-| `test_workflow_structure.py` | Workflow structural validation tests                 | Debugging validation failures                                      |
-| `test_workflow_steps.py`     | Exhaustive parametrized tests for all workflow steps | Running workflow tests, debugging failures                         |
-| `test_qr_verify_routing.py`  | QR verify routing, confirm/summary text, decompose/verify dispatch text, walkthrough order, step-count constants | Debugging QR verify routing; changing shared/steps.py dispatch text or decompose steps |
-| `test_domain_types.py`       | Unit tests for BoundedInt, ChoiceSet, Constant       | Testing domain type behavior                                       |
-| `test_generation.py`         | Schema extraction and input generation for tests     | Modifying test case generation                                     |
-| `test_ast.py`                | Property-based AST node and renderer tests           | Testing AST construction and rendering                             |
-| `test_serena_policy.py`      | Serena MCP tool-name, facade-method sync, repo-wide hallucination scan, agent grant and preamble guards | Changing agents tools lists, code-navigation convention, serena.py |
-| `test_qr_cli.py`             | Verdict transition matrix, iteration stamping and backfill | Changing update-item rules, increment_qr_iteration |
-| `test_plan_scope.py`         | Plan file scope union, porcelain parsing, delta classification | Changing fix-mode scope guidance or plan_scope.py |
-| `test_plan_handoff.py`       | Provenance header round-trip, executor state resolution, DELIVER block | Changing plan.md provenance or executor --plan-file |
-
-## Test Execution
-
-```bash
-# Run all tests (canonical: pydantic and hypothesis tests run instead of skipping)
-uvx --with pydantic --with hypothesis pytest tests/ -v
-
-# Run specific test file
-pytest tests/test_workflow_steps.py -v
-
-# Run tests for specific workflow
-pytest tests/ -k deepthink -v
-
-# Run import tests only
-pytest tests/test_workflow_import.py -v
-
-# Run structure validation tests only
-pytest tests/test_workflow_structure.py -v
-```
--- a/skills/web-fetch/CLAUDE.md
+++ /dev/null
@@ -1,10 +0,0 @@
-# web-fetch/
-
-Reference documentation for fetching web pages with trafilatura (WebFetch replacement).
-
-## Files
-
-| File        | What                                          | When to read                          |
-| ----------- | --------------------------------------------- | ------------------------------------- |
-| `SKILL.md`  | Fetch recipes, flags, context discipline      | Reading any URL or web page           |
-| `README.md` | Why WebFetch is disabled, alternatives, trade-offs | Understanding the design choice  |

```

**Documentation:**

```diff
--- a/.github/CLAUDE.md
+++ /dev/null

```


## Execution Waves

- W-001: M-001, M-002, M-003, M-004, M-005
