---
name: aquarium
description: Run aquarium benchmark tasks 1-3, each in its own subagent
disable-model-invocation: true
---

If `work/` exists, stop and ask the user to move it away first.

Launch a new `aquarium` subagent for each prompt below, waiting for each to finish before the next. Do not read the specs or code yourself. Stop if one fails.

1. Spec: aquarium-task-1. Also create work/go.mod (module aquarium, go 1.21).
2. Spec: aquarium-task-2. Existing code: work/main.go.
3. Spec: aquarium-task-3. Existing code: work/main.go.

Report a table of task, duration, tokens, and result, using the usage data returned by each subagent.
