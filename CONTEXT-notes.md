# Context size vs speed

How much context fits on a 24GB card, and what it costs in speed, for each number of expert layers moved to the CPU (`--n-cpu-moe`).

Context sizes are in tokens, with k = 1024: 128k is 131072 tokens, and an 8k step is 8192 tokens. Memory is given separately, in MiB.

Hardware: RTX 4090 24GB, i9-13900K, 62GB RAM.

Model: Qwen4-35B-A3B (native context 1M), in two quants: UD-Q4_K_M and Q8_0.

Server flags are the standard ones: `--spec-type draft-mtp --spec-draft-n-max 2 -ot per_layer_token_embd=CPU -ngl 99 -fa on -ctk q8_0 -ctv q8_0 -np 1`.



# UD-Q4_K_M

| n-cpu-moe | max context | prompt tok/s | generate tok/s |
|---:|---:|---:|---:|
| 0 | 56k | 9096 | 155 |
| 1 | 72k | 5056 | 140 |
| 2 | 96k | 3526 | 131 |
| 3 | 120k | 2768 | 120 |
| 4 | 152k (0 MiB spare) | 2329 | 113 |
| 5 | ~176k (est.) | 1934 | 105 |
| 6 | ~200k (est.) | 1678 | 98 |
| 7 | ~224k (est.) | 1450 | 92 |
| 8 | <256k | 1287 | 87 |
| 9 | 256k+ | 1155 | 82 |
| 10 | ~280k (est.) | 1084 | 79 |

Max context means the largest size, in 8k steps, that survived actually filling the context. A server that starts can still crash with out of memory on the first big prompt, so starting up is not enough.

Speeds are from `llama-bench -p 2048 -n 128`, with an empty context and no MTP. Real generation with MTP is faster, and everything gets slower as the context fills.

Rows marked est. are interpolated: each layer moved to the CPU adds roughly 24k of context. The 8 and 9 rows come from earlier 256k tests: n=8 crashed during a full fill, and n=9 passed one.



# Q8_0

| n-cpu-moe | max context | prompt tok/s | generate tok/s |
|---:|---:|---:|---:|
| 16 | under 8k (est.) | 449 | 42 |
| 17 | ~48k (est.) | 431 | 41 |
| 18 | 96k | 424 | 39 |
| 19 | ~136k (est.) | 407 | 38 |
| 20 | 184k | 393 | 37 |
| 21 | ~232k (est.) | 378 | 36 |
| 22 | 272k | 367 | 34 |
| 23 | ~320k (est.) | 360 | 33 |
| 24 | ~368k (est.) | 356 | 32 |

Max context and speeds are measured the same way as for Q4.

Rows marked est. are calculated from the measured ones: each layer moved to the CPU frees 816 MiB, and context costs about 18 MiB per 1k tokens, so each layer adds about 45k of context. Those numbers predicted the tested rows to within 10 MiB of peak VRAM. n=20 crashed at 192k.

Q8_0 is in `/data/Qwen4/models/Q8_0`.



# Notes

- At the max sizes in the tables, VRAM peaks within about 150 MiB of full. Use one 8k step below the max for headroom.
- The GPU dropped off the bus during this testing ("Unknown Error", needed a reset), right after repeated out-of-memory crashes at full VRAM. Don't probe right at the edge.
- Going from n=4 to n=6 gets you about 1.3x the context, for 13% slower generation and 28% slower prompt reading.
- There is no FP8 GGUF for this model; Q8_0 is the 8-bit option. An FP8 KV cache (`-ctk f8_e4m3 -ctv f8_e4m3`) is refused by this llama.cpp build: "FP8 cache is not supported for architecture 'qwen4exp'".
