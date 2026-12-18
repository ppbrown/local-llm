# local-llm

Tools to auto-configure use of a local LLM. Without tuning, you may try
out local AI, and think it worse than its true capacity.

Note that the tuning target is to maximize capability of "One user, One Task"

Currently supported are Qwen4 backend LLM, and opencode CLI for coding

# Requirements

Linux, one NVIDIA GPU, 16GB+ VRAM.


# Scripts

To install Qwen4-35B-A3B and opencode:

    ./install-llm.sh

Builds llama.cpp, downloads the model size that fits your VRAM, installs opencode, and saves settings tuned for your GPU in `~/.config/local-llm/config`.
Installs to `~/Qwen4` by default. Override with `--dir DIR`.
Needs git, cmake, a C++ compiler, the CUDA toolkit, and python3. Downloads 30-65GB.



To code with opencode on the local model:

    ./opencode-cli

Starts the model server if needed, and stops it when you quit opencode.



See `--help` on either for options. `./install-llm.sh --help` also shows the table of VRAM vs model size.
