# local-llm

Tools to auto-configure use of a local LLM. Without tuning, you may try
out local AI, and think it worse than its true capacity.

Note that the tuning target is to maximize capability of "One user, One Task"

Currently supported are Qwen4 backend LLM, and opencode CLI for coding

# Requirements

Linux, one NVIDIA GPU, 16GB+ VRAM.

Building llama.cpp needs git, cmake, a C++ compiler, the CUDA toolkit, and python3.


# Scripts

To install Qwen4-35B-A3B and opencode:

    ./install-llm.sh

Builds llama.cpp, downloads the model size that fits your VRAM, installs opencode, copies `opencode-cli` to `~/.local/bin`, and saves settings tuned for your GPU in `~/.config/local-llm/config`

Installs to `~/Qwen4` by default. Override with `--dir DIR`


Downloads 30-65GB.



To code with opencode on the local model:

    opencode-cli

This starts the model server if needed, and drops you into opencode CLI.
It will stop the LLM server when you quit opencode, unless you pass `--no-stop`. Then `--stop` stops it later, and `--status` tells you if it is running, and with what settings.



To use another quant you have downloaded into `~/Qwen4/models`, such as Q8_0:

    opencode-cli --quant Q8_0

It works out `--ncmoe` for your VRAM and context, unless you pass `--ncmoe` yourself.



See `--help` on either for options. `./install-llm.sh --help` also shows the table of VRAM vs model size.



# Model Choice

The installer picks the quant that fits your VRAM with few expert layers on the CPU, since those cost speed.

On a 24GB RTX 4090, Q6 was compared against the default Q4:

| | Perplexity on code (lower is better) | Generation speed |
|---|---|---|
| UD-Q4_K_M, 4 CPU layers | 2.2309 +/- 0.0195 | ~125 tokens/s |
| UD-Q6_K, 13 CPU layers | 2.2302 +/- 0.0196 | ~65 tokens/s |

Q6 was no better within measurement error, at half the speed and about 3x slower prompt reading, so 24GB uses Q4.

Q8_0 on 24GB needs 20 of 41 expert layers on the CPU at 128K context, and runs at about 37 tokens/s, so it is 3x slower, and with Q6 already matching Q4 it has no quality to gain. The installer uses Q8_0 on 40GB+ cards, where it fits. See CONTEXT-notes.md for context size vs speed on 24GB.
