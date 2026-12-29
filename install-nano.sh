#!/usr/bin/env bash
# UNTESTED on real target hardware: the choices below are best guesses.
# Install llama.cpp, the Mistral 5 Nano (NemoChonk-Nano-95B-A7B) quant that suits this machine, and
# Vibe, then write the settings vibe-cli reads, tuned for maximum capability with one user running
# one task. Single NVIDIA GPU, 16GB VRAM or more. Can live beside install-qwen4.sh: it has its own
# directory, llama.cpp build, settings file and port.

# min RAM MiB | min VRAM MiB | quant | size | note
# Chosen by RAM first: most of this model is experts, which stay in system RAM. How much of the GPU
# to use for them is not worked out here: llama-server --moe-cache-fit measures that at every start.
TIERS=(
  "30000|15000|UD-IQ2_XXS|27GB|noticeably worse than the original model"
  "44000|15000|UD-Q2_K_XL|38GB|"
  "60000|15000|UD-Q4_K_XL|53GB|"
  "60000|39000|UD-Q8_K_XL|58GB|lossless"
)

REPO=unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF
NAME=NemoChonk-Nano-95B-A7B-Preview
MTP_FILE=mtp-$NAME-Q8_0.gguf
VISION_FILE=mmproj-BF16.gguf
DIR=$HOME/Nano; CTX=""; REF=b13805; DRY=0; QUANT=""; GGUF_DIR=""; MTP=0; NOTE=""
CONF_DIR=${XDG_CONFIG_HOME:-$HOME/.config}/local-llm
CONF=$CONF_DIR/nano.config
HERE=$(dirname "$(readlink -f "$0")")

table() {
  local t ram vram quant size note
  printf '  %-9s %-9s %-12s %-6s %s\n' RAM VRAM QUANT SIZE NOTE
  for t in "${TIERS[@]}"; do
    IFS='|' read -r ram vram quant size note <<<"$t"
    printf '  %-9s %-9s %-12s %-6s %s\n' "$(( ram / 1000 ))GB+" "$(( (vram + 1000) / 1000 ))GB+" "$quant" "$size" "$note"
  done
}

usage() {
cat <<EOF
install-nano.sh - install llama.cpp, the Mistral 5 Nano (NemoChonk 95B) quant that suits this
machine and Vibe, then write matching settings for vibe-cli (max capability for one user, one task)

UNTESTED on real target hardware so far. The settings are best guesses.

Usage: install-nano.sh [options]     (no arguments are required)

Options (defaults shown):
  --dir DIR         install location                    (default: $DIR)
  --quant Q         one of the quants below, or UD-IQ3_XXS
                    or UD-Q3_K_XL                       (default: from table)
  --ctx N           context window in tokens            (default: 131072,
                    or 65536 with less than 20GB VRAM)
  --gguf-dir DIR    use the GGUF files in DIR instead of downloading them.
                    They are verified, then hard-linked, or copied if on
                    another disk; the originals stay    (default: download)
  --mtp             also get the 3.5GB MTP draft model and use it by default.
                    May be faster or slower: it takes VRAM from the experts
  --llama-ref REF   llama.cpp tag or branch to build    (default: $REF)
  --dry-run         show the plan, change nothing       (default: off)
  -h, --help        show this help

The last row that fits this machine is used:
$(table)

Stops if there is no NVIDIA GPU, more than one, less than 16GB VRAM or less than 32GB RAM.
Needs git, cmake, a C++ compiler and the CUDA toolkit (nvcc) to build llama.cpp, and
python3 for vibe-cli. Installs Vibe if missing.
Copies vibe-cli to ~/.local/bin, replacing any older copy.
Image input (vibe-cli --vision) needs $VISION_FILE; it is only installed if it is in --gguf-dir.
Settings go to $CONF (the old one is kept as .bak).
A Qwen4 install made by install-qwen4.sh is not touched.
Steps already done are skipped and interrupted downloads resume, so it is safe to re-run.
EOF
}

die() { echo "ERROR: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --dir|--ctx|--llama-ref|--quant|--gguf-dir) [ $# -ge 2 ] || die "$1 needs a value (see --help)" ;;
  esac
  case "$1" in
    -h|--help)   usage; exit 0 ;;
    --dir)       DIR=$2; shift 2 ;;
    --quant)     QUANT=$2; shift 2 ;;
    --ctx)       CTX=$2; shift 2 ;;
    --gguf-dir)  GGUF_DIR=$2; shift 2 ;;
    --mtp)       MTP=1; shift ;;
    --llama-ref) REF=$2; shift 2 ;;
    --dry-run)   DRY=1; shift ;;
    *) die "Unknown option: $1 (see --help)" ;;
  esac
done
[[ -z "$CTX" || "$CTX" =~ ^[1-9][0-9]*$ ]] || die "--ctx must be a number"
[[ "$REF" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die "--llama-ref may only contain letters, digits and . _ -"
DIR=$(realpath -m -- "$DIR")
[[ "$DIR" =~ ^[A-Za-z0-9/._-]+$ ]] || die "--dir may only contain letters, digits and / . _ -"
[ -z "$GGUF_DIR" ] || [ -d "$GGUF_DIR" ] || die "--gguf-dir $GGUF_DIR is not a directory"

# ---- 1) probe the machine and pick a tier ----
command -v nvidia-smi >/dev/null || die "nvidia-smi not found: no NVIDIA GPU or driver."
GPUS=$(nvidia-smi --query-gpu=name,memory.total,compute_cap,driver_version --format=csv,noheader,nounits) \
  || die "nvidia-smi failed: no working NVIDIA GPU. After a driver update, reboot."
[ -n "$GPUS" ] || die "No NVIDIA GPU found."
[ "$(wc -l <<<"$GPUS")" = 1 ] || die "More than one GPU found; this script only handles one:"$'\n'"$GPUS"
IFS=',' read -r GPU VRAM CAP DRIVER <<<"$GPUS"
VRAM=${VRAM// /}; CAP=${CAP// /}; DRIVER=${DRIVER// /}
[[ "$VRAM" =~ ^[0-9]+$ ]] || die "Could not read VRAM size (got '$VRAM')."
[ "$VRAM" -ge 15000 ] || die "$GPU has $VRAM MiB VRAM; 16GB is the minimum."
RAM=$(awk '/^MemTotal/{print int($2/1024)}' /proc/meminfo)
[[ "$RAM" =~ ^[0-9]+$ ]] || die "Could not read RAM size."

if [ -z "$QUANT" ]; then
  for t in "${TIERS[@]}"; do
    IFS='|' read -r min_ram min_vram quant _ note <<<"$t"
    [ "$RAM" -ge "$min_ram" ] && [ "$VRAM" -ge "$min_vram" ] && { QUANT=$quant; NOTE=$note; }
  done
  [ -n "$QUANT" ] || die "This machine has $RAM MiB RAM; 32GB is the minimum."$'\n'"$(table)"
fi
case "$QUANT" in   # how the files are laid out in $REPO
  UD-Q4_K_XL|UD-Q8_K_XL)
    FILES=("$QUANT/$NAME-$QUANT-00001-of-00002.gguf" "$QUANT/$NAME-$QUANT-00002-of-00002.gguf") ;;
  UD-IQ2_XXS|UD-Q2_K_XL|UD-IQ3_XXS|UD-Q3_K_XL)
    FILES=("$NAME-$QUANT.gguf") ;;
  *) die "Unknown --quant $QUANT (see --help)" ;;
esac
if [ -z "$CTX" ]; then
  if [ "$VRAM" -ge 19000 ]; then CTX=131072; else CTX=65536; fi
fi

# Prompt cache in system RAM. Smaller than for Qwen4: the experts already need about 46GB at Q4.
if   [ "$RAM" -ge 120000 ]; then CACHE=16384
elif [ "$RAM" -ge 60000 ]; then CACHE=4096
else CACHE=2048; fi

# One directory per llama.cpp version, so another --llama-ref never reuses a stale build
SRC=$DIR/llama.cpp-$REF
BIN=$SRC/build/bin/llama-server
MDIR=$DIR/models/$QUANT
CLI=$HERE/vibe-cli
CLI_DEST=$HOME/.local/bin/vibe-cli
[ -f "$CLI" ] || die "Missing $CLI; it should be next to install-nano.sh"

cat <<EOF
NOTE: install-nano.sh is UNTESTED on real target hardware; the settings are best guesses.

GPU:      $GPU, $VRAM MiB VRAM, compute $CAP, driver $DRIVER
RAM:      $RAM MiB
Model:    Mistral 5 Nano 95B $QUANT${NOTE:+ ($NOTE)}
Flags:    -c $CTX --moe-cache-fit --cache-ram $CACHE$([ $MTP = 1 ] && echo " --spec-type draft-mtp")
Install:  $DIR
EOF

# ---- look up the downloads, check disk space and build tools before changing anything ----
for c in curl python3; do command -v $c >/dev/null || die "$c not found."; done
find_vibe() { command -v vibe || { [ -x "$HOME/.local/bin/vibe" ] && echo "$HOME/.local/bin/vibe"; }; }
VIBE_HAVE=$(find_vibe)

# remote_info PATH -> "size sha256"
remote_info() {
  curl -sfIL "https://huggingface.co/$REPO/resolve/main/$1" | tr -d '\r"' |
    awk 'tolower($1)=="x-linked-size:"{s=$2} tolower($1)=="x-linked-etag:"{h=$2} END{if(s&&h)print s,h}'
}
size_of() { stat -Lc %s "$1" 2>/dev/null || echo 0; }

P=$DIR; while [ ! -d "$P" ]; do P=$(dirname "$P"); done
FREE=$(df -B1 --output=avail "$P" | tail -1)

# plan REPO_PATH DEST_DIR -> adds to TODO ("path|dest|size|sha256|local file or empty") and to NEED
TODO=(); NEED=0; FROM_DIR=0
plan() {
  local size sha out src=""
  out=$2/$(basename "$1")
  read -r size sha <<<"$(remote_info "$1")"
  [ -n "$sha" ] || die "Could not look up $1 at huggingface.co/$REPO"
  if [ -n "$GGUF_DIR" ] && [ -f "$GGUF_DIR/$(basename "$1")" ]; then
    src=$(readlink -f "$GGUF_DIR/$(basename "$1")"); FROM_DIR=$(( FROM_DIR + 1 ))
    [ "$(size_of "$src")" = "$size" ] || die "$src has the wrong size ($(size_of "$src"), should be $size): incomplete, or another version."
  fi
  if [ "$(size_of "$out")" = "$size" ]; then echo "Have:     $(basename "$1")"
  elif [ -n "$src" ]; then
    echo "Local:    $src"
    [ "$(stat -c %d "$src")" = "$(stat -c %d "$P")" ] || NEED=$(( NEED + size ))
  else
    echo "Download: $(basename "$1") ($(( size / 1000000000 )) GB)"
    NEED=$(( NEED + size - $(size_of "$out.part") ))
  fi
  TODO+=("$1|$out|$size|$sha|$src")
}
for f in "${FILES[@]}"; do plan "$f" "$MDIR"; done
[ -z "$GGUF_DIR" ] || [ $FROM_DIR -gt 0 ] || die "No $QUANT files in $GGUF_DIR (expected $(basename "${FILES[0]}"))"
[ $MTP = 0 ] || plan "$MTP_FILE" "$DIR/models"
if [ -n "$GGUF_DIR" ] && [ -f "$GGUF_DIR/$VISION_FILE" ]; then plan "$VISION_FILE" "$DIR/models"; fi

BUILD=1
[ -x "$BIN" ] && "$BIN" --help 2>&1 | grep -q 'moe-cache-fit' && BUILD=0
if [ $BUILD = 1 ]; then
  NEED=$(( NEED + 3000000000 ))
  PATH=$PATH:/usr/local/cuda/bin
  MISSING=""
  for c in git cmake c++ nvcc; do command -v $c >/dev/null || MISSING="$MISSING $c"; done
fi
echo "Disk:     need $(( NEED / 1000000000 )) GB more, $(( FREE / 1000000000 )) GB free"
echo "Build:    $([ $BUILD = 1 ] && echo "llama.cpp $REF" || echo "skip, already built")"
[ -z "${MISSING:-}" ] || die "Missing build tools:$MISSING (nvcc is in the CUDA toolkit)"
[ "$NEED" -le "$FREE" ] || die "Not enough disk space in $P. Pick another place with --dir."
echo "Vibe:     ${VIBE_HAVE:-will be installed from mistral.ai}"
echo "Command:  $CLI_DEST"
echo "Settings: $CONF"

[ $DRY = 0 ] || { echo "Dry run: nothing changed."; exit 0; }
mkdir -p "$MDIR" "$DIR/logs" || die "Cannot create $DIR"

# ---- 2a) build llama.cpp ----
if [ $BUILD = 1 ]; then
  if [ ! -d "$SRC" ]; then
    # clone under another name first, so an interrupted clone is not taken for a complete one
    rm -rf "$SRC.new"
    git -c advice.detachedHead=false clone --depth 1 --branch "$REF" \
      https://github.com/ggml-org/llama.cpp "$SRC.new" || die "git clone failed"
    mv "$SRC.new" "$SRC" || die "Could not rename $SRC.new"
  else
    echo "Using the existing source in $SRC"
  fi
  cmake -S "$SRC" -B "$SRC/build" -DCMAKE_BUILD_TYPE=Release -DGGML_CUDA=ON \
    -DCMAKE_CUDA_ARCHITECTURES="${CAP//./}" || die "cmake configure failed"
  cmake --build "$SRC/build" --target llama-server -j "$(nproc)" || die "Build failed"
  "$BIN" --help 2>&1 | grep -q 'moe-cache-fit' || die "$BIN lacks --moe-cache-fit; use a newer --llama-ref"
fi

# ---- 2b) get the model files ----
fetch() { # REPO_PATH DEST SIZE SHA256 LOCAL_FILE
  local name; name=$(basename "$1")
  [ "$(size_of "$2")" = "$3" ] && { echo "Already have $name"; return; }
  if [ -n "$5" ]; then
    rm -f "$2.part"
    ln "$5" "$2.part" 2>/dev/null || { echo "Copying $name"; cp "$5" "$2.part"; } || die "Could not copy $5"
  elif [ "$(size_of "$2.part")" != "$3" ]; then
    echo "Downloading $name ($(( $3 / 1000000000 )) GB)"
    curl -fL --retry 5 -C - -o "$2.part" "https://huggingface.co/$REPO/resolve/main/$1" \
      || die "Download failed; re-run to resume."
  fi
  echo "Verifying $name"
  if ! echo "$4  $2.part" | sha256sum -c --status; then
    rm -f "$2.part"   # only our link or copy; a file in --gguf-dir stays
    [ -z "$5" ] || die "Checksum mismatch on $5: damaged, or another version. Without --gguf-dir it is downloaded instead."
    die "Checksum mismatch on $name; re-run to download it again."
  fi
  mv "$2.part" "$2" || die "Could not rename $2.part"
}
for t in "${TODO[@]}"; do
  IFS='|' read -r path out size sha src <<<"$t"
  fetch "$path" "$out" "$size" "$sha" "$src"
done

# ---- 3) install Vibe ----
# Its installer reports failure when ~/.local/bin is not on PATH, so look for the program instead.
if [ -z "$VIBE_HAVE" ]; then
  echo "Installing Vibe..."
  curl -LsSf https://mistral.ai/vibe/install.sh | bash
  [ -n "$(find_vibe)" ] || die "Vibe install failed."
fi

# ---- 4) write the settings vibe-cli reads ----
mkdir -p "$CONF_DIR" || die "Cannot create $CONF_DIR"
cat > "$CONF.new" <<EOF || die "Could not write $CONF"
# Written by install-nano.sh for: $GPU, $VRAM MiB VRAM, $RAM MiB RAM. Read by vibe-cli.
# You may edit these; re-running install-nano.sh rewrites them (keeping a .bak).
DIR=$DIR
BIN=$BIN
QUANT=$QUANT
CTX=$CTX
CACHE=$CACHE
MTP=$MTP
PORT=8081
EFFORT=high
HOST=127.0.0.1
EOF
if cmp -s "$CONF.new" "$CONF"; then rm -f "$CONF.new"; echo "$CONF is already up to date"
else
  [ -e "$CONF" ] && cp -p "$CONF" "$CONF.bak" && echo "Backed up old settings to $CONF.bak"
  mv "$CONF.new" "$CONF" && echo "Wrote $CONF" || die "Could not write $CONF"
fi

# ---- 5) put vibe-cli on PATH ----
if cmp -s "$CLI" "$CLI_DEST" && [ -x "$CLI_DEST" ]; then echo "$CLI_DEST is already up to date"
else
  # install, not cp: it replaces the file, so a running vibe-cli keeps its old version
  install -D -m 755 "$CLI" "$CLI_DEST" || die "Could not write $CLI_DEST"
  echo "Copied vibe-cli to $CLI_DEST"
fi

# An opencode-cli from before Nano support does not know to stop a Nano server that was left running
OC_DEST=$HOME/.local/bin/opencode-cli
if [ -f "$OC_DEST" ] && ! grep -q nano.config "$OC_DEST"; then
  echo
  echo "NOTE: $OC_DEST is an older version that does not know about vibe-cli."
  echo "To switch freely between the two, re-run install-qwen4.sh once; it skips what is already done."
fi

echo
case ":$PATH:" in
  *":$HOME/.local/bin:"*) echo "Done. To code:  cd your-project && vibe-cli" ;;
  *) echo "Done. To code:  cd your-project && $CLI_DEST"
     echo "Add $HOME/.local/bin to your PATH to run it as just: vibe-cli" ;;
esac
