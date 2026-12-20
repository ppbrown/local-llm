---
description: Run aquarium benchmark tasks 1-3 sequentially, each in its own subagent context
---

Run the aquarium benchmark. For each of aquarium-task-1, aquarium-task-2, aquarium-task-3, in that order:

1. Record the start time: run `date +%s` and note the value.
2. Launch the `aquarium` subagent with the prompt "Run aquarium-task-N" (N = 1, 2, 3).
3. When the child reports back, run `date +%s` again and compute the duration in seconds/minutes.

Wait for each child to finish before launching the next one, so each task gets a fresh, full context. If a task fails, stop and report which one.

When all three are done, report a table with task, duration, and result for each, plus the location of the built binary.