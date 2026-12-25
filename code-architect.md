
# code-architect

I have written a custom command, written for opencode

The command looks in the current directory for a file named "spec".
It will then create split-up versions of the spec, suitable for easier parsing by agents.
It will then run individual agents for each file

The purpose of this is to attempt to leverage maximum use of local-llm limited context space.
A single task that is too complex for a 128k token context, may be better conquered if it can
be split up into seperate modular tasks.

# Current location:

I originally developed it within this repo, but have since split it out into its own repo:

https://github.com/ppbrown/code-architect
