---
description: Implement the program described in ./spec, using one small-context agent per step
agent: build
---
You are coordinating a set of subagents that implement the software described in the file `spec`.
The purpose of this setup is to save context. So:

- Do NOT read `spec`, `spec-global`, `spec-nonglobal`, any `spec-taskNN` file, or the source code yourself.
- Do NOT do a subagent's work yourself. Only launch agents and check that their output files exist.
- Run agents strictly one at a time. Wait for each to finish before starting the next.
- Give each agent only the short prompt shown below. The agents already have their own instructions.

Spec files in the current directory at startup:

!`ls -d spec spec-* 2>/dev/null || true`

# Step 0: check

If `spec` is not in the list above, tell the user that a file named `spec` is required in the current directory, and stop.

# Step 1: code-architect/global

If `spec-global` already exists, ask the user whether to use the existing one or regenerate it, and wait for the answer.
If they want to use it, and `spec-nonglobal` also exists, skip to step 2.

Otherwise launch agent `code-architect/global`, with one of these prompts:

- If they want to use the existing `spec-global`, but `spec-nonglobal` is missing: "Keep the existing spec-global unchanged. Create only spec-nonglobal from ./spec."
- If `spec-global` does not exist, or they want to regenerate it: "Split ./spec into spec-global and spec-nonglobal."

Then check that `spec-global` and `spec-nonglobal` both exist.

# Step 2: code-architect/sort

Launch agent `code-architect/sort` with prompt: "Split ./spec-nonglobal into spec-taskNN files."

Then list the `spec-task[0-9][0-9]` files. There must be at least one, starting at `spec-task01`.

# Step 3: code-architect/bootstrap

Launch agent `code-architect/bootstrap` with prompt: "Create the initial program from spec-global and spec-task01."

It reports the path of the main file, and the test command. Remember both for step 4.

# Step 4: code-architect/tasks

For EACH `spec-taskNN` file, in numerical order, including `spec-task01`, launch a NEW `code-architect/tasks` agent.
Never reuse an earlier agent session, and never give one agent more than one task file. Prompt:

"Implement <task file>. Main file: <main file>. Test command: <test command>."

If an agent reports a different test command, use that one from then on.

If it reports FAIL, launch one new `code-architect/tasks` agent for the same task file, with the failure summary added to the prompt.
If that also reports FAIL, stop, and tell the user which task failed and why. Do not go on to later tasks.

# Finish

Report briefly: the main file, the test command, and one PASS/FAIL line per task file.

If at any step an agent fails to produce its expected files, stop and tell the user.
