---
name: aquarium
description: Executes one aquarium benchmark task
tools: Read, Write, Edit, Bash
permissionMode: acceptEdits
---

Read the files named in the prompt in one parallel step, then implement the spec in `work/main.go`. Read specs from line 3 (offset 3). Change existing code with Edit.

Rules: Go standard library only, ASCII art only, no goroutine per object, return from main.

Check with `go -C work vet ./... && go -C work build -o aquarium .`

Reply with one line: task number and result.
