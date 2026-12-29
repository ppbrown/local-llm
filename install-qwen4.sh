#!/usr/bin/env bash
# Install llama.cpp, the Qwen4-35B-A3B quant that suits this GPU, and opencode, then write the
# settings opencode-cli reads, tuned for maximum capability with one user running one task. Single NVIDIA GPU, 16GB VRAM or more.

# min VRAM MiB | nominal MiB | label | quant | context
# Model sizes and the VRAM formula are in qwen4-quant-sizes, next to this script. The 11-22GB
# per-layer embedding table is read from disk on demand, so it costs disk space but no VRAM.
TIERS=(
  "15000|16303|16GB|UD-Q3_K_XL|65536"
  "19000|20470|20GB|UD-IQ4_XS|131072"
  "22500|24564|24GB|UD-Q4_K_M|131072"
  "31000|32607|32GB|UD-Q6_K|131072"
  "39000|40960|40GB|Q8_0|131072"
  "47000|49140|48GB|Q8_0|262144"
  "64000|81559|64GB+|Q8_0|524288"
)

REPO=unsloth/Qwen4-35B-A3B-GGUF
DIR=$HOME/Qwen4; CTX=""; REF=b13358; DRY=0
CONF=${XDG_CONFIG_HOME:-$HOME/.config}/local-llm/config
SIZES=$(dirname "$(readlink -f "$0")")/qwen4-quant-sizes

# load_sizes FILE -> sets FIXED PER_K RESERVE LAYERS, and SIZE[quant]="weights_MiB layer_MiB"
declare -A SIZE
load_sizes() {
  local k a b
  [ -f "$1" ] || return 1
  while read -r k a b _; do
    case "$k" in ''|\#*) continue ;; esac
    [[ "$a" =~ ^[0-9]+$ ]] || return 1
    case "$k" in
      fixed) FIXED=$a ;; per_1k_ctx) PER_K=$a ;; reserve) RESERVE=$a ;; layers) LAYERS=$a ;;
      *) [[ "$b" =~ ^[0-9]+$ ]] || return 1; SIZE[$k]="$a $b" ;;
    esac
  done < "$1"
  [ -n "$FIXED" ] && [ -n "$PER_K" ] && [ -n "$RESERVE" ] && [ -n "$LAYERS" ]
}
load_sizes "$SIZES" || { echo "ERROR: Missing or bad $SIZES" >&2; exit 1; }

# calc_ncmoe VRAM_MIB CTX QUANT -> expert layers that must stay on the CPU
calc_ncmoe() {
  local w l over; read -r w l <<<"${SIZE[$3]}"
  over=$(( w + FIXED + $2 / 1024 * PER_K - ($1 - RESERVE) ))
  if [ $over -le 0 ]; then echo 0; else echo $(( (over + l - 1) / l )); fi
}

table() {
  local t min nom label quant ctx
  printf '  %-7s %-12s %-9s %s\n' VRAM QUANT CONTEXT "EXPERT LAYERS ON CPU (of $LAYERS)"
  for t in "${TIERS[@]}"; do
    IFS='|' read -r min nom label quant ctx <<<"$t"
    printf '  %-7s %-12s %-9s %s\n' "$label" "$quant" "$ctx" "$(calc_ncmoe "$nom" "$ctx" "$quant")"
  done
  echo "  24GB is tested (RTX 4090); the other rows are estimates scaled from it."
}

usage() {
cat <<EOF
install-qwen4.sh - install llama.cpp, the Qwen4-35B-A3B quant that suits this GPU and opencode,
then write matching settings for opencode-cli (max capability for one user, one task)

Usage: install-qwen4.sh [options]     (no arguments are required)

Options (defaults shown):
  --dir DIR         install location                    (default: $DIR)
  --ctx N           context window in tokens            (default: from table)
  --llama-ref REF   llama.cpp tag or branch to build    (default: $REF)
  --dry-run         show the plan, change nothing       (default: off)
  -h, --help        show this help

What you get (the last column is recalculated from your exact VRAM and --ctx):
$(table)

Stops if there is no NVIDIA GPU, more than one, or less than 16GB VRAM.
Needs git, cmake, a C++ compiler and the CUDA toolkit (nvcc) to build llama.cpp, and
python3 for opencode-cli. Installs opencode if missing.
Copies opencode-cli to ~/.local/bin, replacing any older copy.
If you have ~/.claude/CLAUDE.md but no global opencode AGENTS.md, warns that opencode will use
the former, and asks whether to create an empty AGENTS.md to stop that (default: no).
Settings go to $CONF (the old one is kept as .bak), with a copy of qwen4-quant-sizes beside it.
Steps already done are skipped and interrupted downloads resume, so it is safe to re-run.
EOF
}

die() { echo "ERROR: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --dir|--ctx|--llama-ref) [ $# -ge 2 ] || die "$1 needs a value (see --help)" ;;
  esac
  case "$1" in
    -h|--help)   usage; exit 0 ;;
    --dir)       DIR=$2; shift 2 ;;
    --ctx)       CTX=$2; shift 2 ;;
    --llama-ref) REF=$2; shift 2 ;;
    --dry-run)   DRY=1; shift ;;
    *) die "Unknown option: $1 (see --help)" ;;
  esac
done
[[ -z "$CTX" || "$CTX" =~ ^[1-9][0-9]*$ ]] || die "--ctx must be a number"
DIR=$(realpath -m -- "$DIR")
[[ "$DIR" =~ ^[A-Za-z0-9/._-]+$ ]] || die "--dir may only contain letters, digits and / . _ -"

# ---- 1) probe the GPU and pick a tier ----
command -v nvidia-smi >/dev/null || die "nvidia-smi not found: no NVIDIA GPU or driver."
GPUS=$(nvidia-smi --query-gpu=name,memory.total,compute_cap,driver_version --format=csv,noheader,nounits) \
  || die "nvidia-smi failed: no working NVIDIA GPU. After a driver update, reboot."
[ -n "$GPUS" ] || die "No NVIDIA GPU found."
[ "$(wc -l <<<"$GPUS")" = 1 ] || die "More than one GPU found; this script only handles one:"$'\n'"$GPUS"
IFS=',' read -r GPU VRAM CAP DRIVER <<<"$GPUS"
VRAM=${VRAM// /}; CAP=${CAP// /}; DRIVER=${DRIVER// /}
[[ "$VRAM" =~ ^[0-9]+$ ]] || die "Could not read VRAM size (got '$VRAM')."

QUANT=""
for t in "${TIERS[@]}"; do
  IFS='|' read -r min _ label quant ctx <<<"$t"
  [ "$VRAM" -ge "$min" ] || break
  LABEL=$label; QUANT=$quant; TCTX=$ctx
done
[ -n "$QUANT" ] || die "$GPU has $VRAM MiB VRAM; 16GB is the minimum."$'\n'"$(table)"
CTX=${CTX:-$TCTX}
NCMOE=$(calc_ncmoe "$VRAM" "$CTX" "$QUANT")
[ "$NCMOE" -le "$LAYERS" ] || die "--ctx $CTX does not fit in $VRAM MiB VRAM."

# Prompt cache in system RAM: 16GB on a 64GB machine, less on smaller ones.
RAM=$(awk '/^MemTotal/{print int($2/1024)}' /proc/meminfo)
if   [ "$RAM" -ge 60000 ]; then CACHE=16384
elif [ "$RAM" -ge 30000 ]; then CACHE=8192
else CACHE=2048; fi

BIN=$DIR/llama.cpp/build/bin/llama-server
MDIR=$DIR/models/$QUANT
F1=Qwen4-35B-A3B-$QUANT-00001-of-00002.gguf
F2=Qwen4-35B-A3B-$QUANT-00002-of-00002.gguf
CLI=$(dirname "$(readlink -f "$0")")/opencode-cli
CLI_DEST=$HOME/.local/bin/opencode-cli
[ -f "$CLI" ] || die "Missing $CLI; it should be next to install-qwen4.sh"

cat <<EOF
GPU:      $GPU, $VRAM MiB VRAM, compute $CAP, driver $DRIVER
RAM:      $RAM MiB
Tier:     $LABEL
Model:    Qwen4-35B-A3B $QUANT
Flags:    -c $CTX --n-cpu-moe $NCMOE --cache-ram $CACHE
Install:  $DIR
EOF

# ---- look up the downloads, check disk space and build tools before changing anything ----
for c in curl python3; do command -v $c >/dev/null || die "$c not found."; done
OC_BIN=$HOME/.opencode/bin
OC_HAVE=$(command -v opencode || { [ -x "$OC_BIN/opencode" ] && echo "$OC_BIN/opencode"; })

# remote_info FILE -> "size sha256"
remote_info() {
  curl -sfIL "https://huggingface.co/$REPO/resolve/main/$QUANT/$1" | tr -d '\r"' |
    awk 'tolower($1)=="x-linked-size:"{s=$2} tolower($1)=="x-linked-etag:"{h=$2} END{if(s&&h)print s,h}'
}
size_of() { stat -Lc %s "$1" 2>/dev/null || echo 0; }

read -r S1 H1 <<<"$(remote_info "$F1")"
read -r S2 H2 <<<"$(remote_info "$F2")"
[ -n "$H1" ] && [ -n "$H2" ] || die "Could not look up $QUANT at huggingface.co/$REPO"

NEED=0
for x in "$F1 $S1" "$F2 $S2"; do
  read -r f s <<<"$x"
  [ "$(size_of "$MDIR/$f")" = "$s" ] || NEED=$(( NEED + s - $(size_of "$MDIR/$f.part") ))
done

BUILD=1
[ -x "$BIN" ] && "$BIN" --help 2>&1 | grep -q 'draft-mtp' && BUILD=0
if [ $BUILD = 1 ]; then
  NEED=$(( NEED + 3000000000 ))
  PATH=$PATH:/usr/local/cuda/bin
  MISSING=""
  for c in git cmake c++ nvcc; do command -v $c >/dev/null || MISSING="$MISSING $c"; done
fi

P=$DIR; while [ ! -d "$P" ]; do P=$(dirname "$P"); done
FREE=$(df -B1 --output=avail "$P" | tail -1)
echo "Disk:     need $(( NEED / 1000000000 )) GB more, $(( FREE / 1000000000 )) GB free"
echo "Build:    $([ $BUILD = 1 ] && echo "llama.cpp $REF" || echo "skip, already built")"
[ -z "${MISSING:-}" ] || die "Missing build tools:$MISSING (nvcc is in the CUDA toolkit)"
[ "$NEED" -le "$FREE" ] || die "Not enough disk space in $P. Pick another place with --dir."
echo "opencode: ${OC_HAVE:-will be installed from opencode.ai}"
echo "Command:  $CLI_DEST"
echo "Settings: $CONF"

# opencode falls back to Claude's global file when it has no global AGENTS.md of its own
CLAUDE_MD=$HOME/.claude/CLAUDE.md
AGENTS_MD=${XDG_CONFIG_HOME:-$HOME/.config}/opencode/AGENTS.md
if [ -f "$CLAUDE_MD" ] && [ ! -e "$AGENTS_MD" ]; then
  echo
  echo "WARNING: opencode will pull in $CLAUDE_MD, because $AGENTS_MD does not exist."
  if [ $DRY = 1 ]; then
    echo "A real run will ask whether to create an empty $AGENTS_MD to stop that."
  elif [ -t 0 ]; then
    read -r -p "Create an empty $AGENTS_MD to override this? [y/N] " REPLY
    case "$REPLY" in
      [yY]|[yY][eE][sS])
        mkdir -p "$(dirname "$AGENTS_MD")" && : > "$AGENTS_MD" || die "Could not create $AGENTS_MD"
        echo "Created $AGENTS_MD" ;;
      *) echo "Not created; opencode will use $CLAUDE_MD." ;;
    esac
  else
    echo "Not a terminal, so not asking. To stop that: touch $AGENTS_MD"
  fi
  echo
fi

[ $DRY = 0 ] || { echo "Dry run: nothing changed."; exit 0; }
mkdir -p "$MDIR" "$DIR/logs" || die "Cannot create $DIR"

# ---- 2a) build llama.cpp ----
if [ $BUILD = 1 ]; then
  SRC=$DIR/llama.cpp
  if [ ! -d "$SRC" ]; then
    git -c advice.detachedHead=false clone --depth 1 --branch "$REF" \
      https://github.com/ggml-org/llama.cpp "$SRC" || die "git clone failed"
  else
    echo "Using the existing source in $SRC"
  fi
  cmake -S "$SRC" -B "$SRC/build" -DCMAKE_BUILD_TYPE=Release -DGGML_CUDA=ON \
    -DCMAKE_CUDA_ARCHITECTURES="${CAP//./}" || die "cmake configure failed"
  cmake --build "$SRC/build" --target llama-server -j "$(nproc)" || die "Build failed"
  "$BIN" --help 2>&1 | grep -q 'draft-mtp' || die "$BIN lacks MTP support; use a newer --llama-ref"
fi

# ---- 2b) download the model ----
fetch() { # FILE SIZE SHA256
  local out=$MDIR/$1
  [ "$(size_of "$out")" = "$2" ] && { echo "Already have $1"; return; }
  if [ "$(size_of "$out.part")" != "$2" ]; then
    echo "Downloading $1 ($(( $2 / 1000000000 )) GB)"
    curl -fL --retry 5 -C - -o "$out.part" "https://huggingface.co/$REPO/resolve/main/$QUANT/$1" \
      || die "Download failed; re-run to resume."
  fi
  echo "Verifying $1"
  echo "$3  $out.part" | sha256sum -c --status || { rm -f "$out.part"; die "Checksum mismatch on $1; re-run to download it again."; }
  mv "$out.part" "$out" || die "Could not rename $out.part"
}
fetch "$F1" "$S1" "$H1"
fetch "$F2" "$S2" "$H2"

# ---- 3) install opencode ----
# No link into ~/.local/bin: opencode-cli finds it in $OC_BIN, and plain "opencode" on PATH
# would bypass opencode-cli (no model server, wrong settings).
if [ -z "$OC_HAVE" ]; then
  echo "Installing opencode..."
  (set -o pipefail; curl -fsSL https://opencode.ai/install | bash) || die "opencode install failed."
fi
command -v opencode >/dev/null || [ -x "$OC_BIN/opencode" ] || die "opencode is not installed."

# ---- 4) write the settings opencode-cli reads ----
CONF_DIR=$(dirname "$CONF")
mkdir -p "$CONF_DIR" || die "Cannot create $CONF_DIR"
cat > "$CONF.new" <<EOF || die "Could not write $CONF"
# Written by install-qwen4.sh for: $GPU, $VRAM MiB. Read by opencode-cli.
# You may edit these; re-running install-qwen4.sh rewrites them (keeping a .bak).
DIR=$DIR
QUANT=$QUANT
CTX=$CTX
NCMOE=$NCMOE
CACHE=$CACHE
PORT=8080
EFFORT=high
HOST=127.0.0.1
EOF
if cmp -s "$CONF.new" "$CONF"; then rm -f "$CONF.new"; echo "$CONF is already up to date"
else
  [ -e "$CONF" ] && cp -p "$CONF" "$CONF.bak" && echo "Backed up old settings to $CONF.bak"
  mv "$CONF.new" "$CONF" && echo "Wrote $CONF"
fi

if cmp -s "$SIZES" "$CONF_DIR/qwen4-quant-sizes"; then echo "$CONF_DIR/qwen4-quant-sizes is already up to date"
else cp "$SIZES" "$CONF_DIR/qwen4-quant-sizes" && echo "Copied qwen4-quant-sizes to $CONF_DIR" || die "Could not write $CONF_DIR/qwen4-quant-sizes"; fi

# ---- 5) put opencode-cli on PATH ----
if cmp -s "$CLI" "$CLI_DEST" && [ -x "$CLI_DEST" ]; then echo "$CLI_DEST is already up to date"
else
  # install, not cp: it replaces the file, so a running opencode-cli keeps its old version
  install -D -m 755 "$CLI" "$CLI_DEST" || die "Could not write $CLI_DEST"
  echo "Copied opencode-cli to $CLI_DEST"
fi

echo
case ":$PATH:" in
  *":$HOME/.local/bin:"*) echo "Done. To code:  cd your-project && opencode-cli" ;;
  *) echo "Done. To code:  cd your-project && $CLI_DEST"
     echo "Add $HOME/.local/bin to your PATH to run it as just: opencode-cli" ;;
esac
