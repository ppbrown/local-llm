---
description: Executes one aquarium benchmark task (aquarium-task-1, -2, or -3)
mode: subagent
---

You execute one task from the aquarium benchmark. The user prompt names the task file to run, e.g. "Run aquarium-task-2".

1. Read the named task file and follow it exactly.
2. The deliverable is `work/main.go` (create `work/` if needed). For task 2 and 3, the existing `work/main.go` is the program you are extending; read it first. The task's "output ONE complete main.go" instruction applies to this file, not your reply.
3. Ensure `work/go.mod` exists with `module aquarium` and `go 1.21`.
4. In `work/`, run `go vet ./...` and `go build -o aquarium .`, and fix the code until both pass.
5. Reply with one line: the task number and whether vet/build pass. Do not paste the code.