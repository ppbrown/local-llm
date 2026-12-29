# local-llm

Tools to auto-configure use of a local LLM. Without tuning, you may try
out local AI, and think it worse than its true capacity.

Note that the tuning target is to maximize capability of "One user, One Task"

Currently supported:

- Qwen4 backend LLM, with opencode CLI for coding
- Mistral 5 Nano backend LLM, with Mistral Vibe CLI for coding (**UNTESTED**)

# Requirements

Linux, one NVIDIA GPU, 16GB+ VRAM.

Building llama.cpp needs git, cmake, a C++ compiler, the CUDA toolkit, and python3.

# Install

You may choose to install Qwen4, or Mistral, or both.
Just don' try running both at the same tie.


# Qwen4 Path

To install Qwen4-35B-A3B and opencode (front end)

    ./install-qwen4.sh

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



See `--help` on either for options. `./install-qwen4.sh --help` also shows the table of VRAM vs model size.



# Mistral 5 Nano (UNTESTED)

**UNTESTED: `install-nano.sh` and `vibe-cli` have not been run on real target hardware yet. The settings are best guesses.**

To install Mistral 5 Nano (NemoChonk-Nano-95B-A7B) and Mistral Vibe (front end)

    ./install-nano.sh

It needs 32GB+ RAM as well as 16GB+ VRAM, because most of the model stays in system RAM. With 64GB RAM it uses the 4-bit quant, a 53GB download. If you already have the GGUF files, use them with `--gguf-dir DIR`.

It installs to `~/Nano`, with its own llama.cpp build, and saves settings in `~/.config/local-llm/nano.config`. An existing Qwen4 install is not touched.

To code with Vibe on the local model:

    vibe-cli

It takes the same `--no-stop`, `--stop` and `--status` options as `opencode-cli`. `vibe-cli --status` also shows how llama.cpp chose to divide the model between GPU and RAM.

## Switching between the two

Quit one, then start the other. The GPU only has room for one model, so if a server was left running with `--no-stop`, the other command stops it first. If the other command is still open, you get an error telling you to quit it.

If you installed Qwen4 before Nano support was added, re-run its installer once, with the same options as before. It skips what is already done, and updates `opencode-cli`:

    ./install-qwen4.sh



# Model Choice

The installer picks the quant that fits your VRAM with few expert layers on the CPU, since those cost speed.

On a 24GB RTX 4090, Q6 was compared against the default Q4:

| | Perplexity on code (lower is better) | Generation speed |
|---|---|---|
| UD-Q4_K_M, 4 CPU layers | 2.2309 +/- 0.0195 | ~125 tokens/s |
| UD-Q6_K, 13 CPU layers | 2.2302 +/- 0.0196 | ~65 tokens/s |

Q6 was no better within measurement error, at half the speed and about 3x slower prompt reading, so 24GB uses Q4.

Q8_0 on 24GB needed 20 of 41 expert layers on the CPU at 128K context, and runs at about 37 tokens/s, so it is 3x slower. Because of this, the installer will default to Q8_0 only on 40GB+ cards,
where it fits fully on GPU. 
See [CONTEXT-notes.md](CONTEXT-nodes.md) for context size vs speed on 24GB.

# Temperature

I read that for coding, a lower temperature is better. So I lowered default temp from 1.0, to 0.6

# Effort level vs context size

When considering whether to use effort high (the default), or xhigh, I originally thought,
"well, its going to be thinking more, so I should probably give it more context".

It turns out this was a mistake. Giving it 200k on the benchmark long prompt got it stuck
on a thinking loop,
where it spent 20 minutes thinking, without changing the code, before exit.
Keeping it at 128k gave a good result in a good amount of time.

Incidentally, using Q8 took 1h, vs xhigh 128k 11min.
A claude analysis of code quality between those two suggests,

> If you care about matching the spec, take xhigh-default.
> If you'd rather maintain the code, take Q8.

