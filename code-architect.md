
# code-architect

This is actually a custom command, written for the opencode harness, implemented under .opencode/

The command looks in the current directory for a file named "spec".
It will then create split-up versions of the spec, suitable for easier parsing by agents.
It will then run individual agents for each file

The purpose of this is to attempt to leverage maximum use of local-llm limited context space.
A single task that is too complex for a 128k token context, may be better conquered if it can
be split up into seperate modular tasks.

## spec-global

"spec-global" is a special extraction of global rules from the original spec file. It will be
included by all agents

It is the one file that is reasonably expected to be human edited. There are two reasons you might
consider this:

a) You know ahead of time that you want to hand-create some kind of global context for the agents,
that is either more detailed, or less detailed, than what might be drawn out of the full spec

b) You have already run the code-architect once, and want to put in a particular constraint before re-running
