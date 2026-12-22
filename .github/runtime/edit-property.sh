#!/bin/bash
# Property check for edited model definitions. Each seed applies one to three
# random drop, swap, reorder, or re-parameterize edits to a chat definition of the file's
# architecture (llama or qwen3) with sed and awk, then runs the result on CPU. Any
# non-zero exit fails the check, except a refusal at definition time that names the tensor
# whose shape the edited definition no longer matches.
#
# Environment:
#   RECIPE_BIN            recipe binary (default: target/release/recipe)
#   RECIPE_EDIT_GGUF      GGUF the definitions read
#   EDIT_PROPERTY_SEEDS   seeds to run (default: 1 through 12)
#   EDIT_PROPERTY_DIR     scratch directory for definitions and logs
#   EDIT_PROPERTY_TIMEOUT seconds allowed for each run (default: 900)
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
bin=${RECIPE_BIN:-$root/target/release/recipe}
gguf=${RECIPE_EDIT_GGUF:?RECIPE_EDIT_GGUF must name a GGUF file}
arch=$("$bin" keys "$gguf" | sed -n 's/^general\.architecture\."\(.*\)"$/\1/p')
case $arch in
	qwen3) head=qwen3.attention.key_length qk=.qk\(rms\) ;;
	llama) head=llama.rope.dimension_count qk= ;;
	*) echo "no definition for the architecture \"$arch\" of $gguf" >&2; exit 2 ;;
esac
seeds=${EDIT_PROPERTY_SEEDS:-$(seq 1 12)}
dir=${EDIT_PROPERTY_DIR:-$(mktemp -d)}
limit=${EDIT_PROPERTY_TIMEOUT:-900}
T=$'\t'
mkdir -p "$dir"

# The unedited definition. Its loop body holds an attention residual, then a feed-forward residual.
base() {
cat <<'DEFINITION'
use recipe::*;
use recipe::infer::{cached, input, out, pp, tg, time};

const GGUF: &str = "@GGUF@";

#[rustfmt::skip]
fn main() {
	let data = recipe.data(GGUF);

	let mut model = recipe.model()
		.no(bias)
		.embed(tokenizer.ggml.tokens, @ARCH@.embedding_length);

	for _ in 0..@ARCH@.block_count {
		model = model
			.res([
				norm(rms),
				attn(@ARCH@.attention.head_count).kv(@ARCH@.attention.head_count_kv)
					.width(@HEAD@)@QK@
					.rope(neox, @HEAD@, @ARCH@.rope.freq_base),
			])
			.res([
				norm(rms),
				layer(@ARCH@.feed_forward_length).silu()
					* layer(@ARCH@.feed_forward_length),
				layer(@ARCH@.embedding_length),
			]);
	}

	model = model.norm(rms).layer(tokenizer.ggml.tokens);

	recipe.infer().chat([time, pp, tg, input, out, cached]).run(&model, &data);
}
DEFINITION
}

# Line numbers of the attention residual (L1..E1) and the feed-forward residual (L2..E2).
anchors() {
	L1=$(grep -nxF "$T$T$T.res([" "$1" | sed -n 1p | cut -d: -f1)
	L2=$(grep -nxF "$T$T$T.res([" "$1" | sed -n 2p | cut -d: -f1)
	[ -n "$L1" ] && [ -n "$L2" ] || return 1
	E1=$(awk -v s="$L1" -v t="$T" 'NR > s && index($0, t t t "])") == 1 { print NR; exit }' "$1")
	E2=$(awk -v s="$L2" -v t="$T" 'NR > s && index($0, t t t "])") == 1 { print NR; exit }' "$1")
}

# Each edit writes the edited definition to stdout and fails when its anchor is absent.
edit_drop_residual() {
	anchors "$1" || return 1
	if [ "$2" -eq 1 ]; then
		sed "${L1},${E1}d" "$1"
	else
		sed -e "${E1}s/)\$/);/" -e "${L2},${E2}d" "$1"
	fi
}

edit_swap_residuals() {
	anchors "$1" || return 1
	{
		sed -n "1,$((L1 - 1))p" "$1"
		sed -n "${L2},${E2}p" "$1" | sed '$s/]);$/])/'
		sed -n "${L1},${E1}p" "$1" | sed '$s/])$/]);/'
		sed -n "$((E2 + 1)),\$p" "$1"
	}
}

# The first argument is the residual, 1 for attention and 2 for feed-forward.
edit_layer_norm() {
	anchors "$1" || return 1
	local line=$(( $2 == 1 ? L1 + 1 : L2 + 1 ))
	sed -n "${line}p" "$1" | grep -q 'norm(rms),' || return 1
	sed "${line}s/norm(rms)/norm(layer)/" "$1"
}

edit_drop_norm() {
	anchors "$1" || return 1
	local line=$(( $2 == 1 ? L1 + 1 : L2 + 1 ))
	sed -n "${line}p" "$1" | grep -q 'norm(rms),' || return 1
	sed "${line}d" "$1"
}

edit_activation() {
	sed 's/silu()/gelu()/' "$1"
}

edit_heads() {
	sed "s/attn($arch.attention.head_count)/attn(8)/" "$1"
}

edit_layers() {
	sed "s/0\.\.$arch\.block_count/0..$2/" "$1"
}

edit_width() {
	sed "s/layer($arch.feed_forward_length)/layer(1024)/g" "$1"
}

kinds=(drop_residual swap_residuals layer_norm drop_norm activation heads layers width)
layer_counts=(10 14 40)

failed=0
checked=0
for seed in $seeds; do
	RANDOM=$seed
	cur="$dir/seed-$seed.rs"
	base | sed "s|@GGUF@|$gguf|;s|@HEAD@|$head|g;s|@QK@|$qk|;s|@ARCH@|$arch|g" > "$cur"
	edits=""
	count=$((1 + RANDOM % 3))
	for _ in $(seq 1 "$count"); do
		kind=${kinds[RANDOM % ${#kinds[@]}]}
		arg=$((1 + RANDOM % 2))
		case $kind in
			layers) arg=${layer_counts[RANDOM % ${#layer_counts[@]}]} ;;
		esac
		if "edit_$kind" "$cur" "$arg" > "$dir/next.rs" 2> /dev/null; then
			mv "$dir/next.rs" "$cur"
			edits="$edits $kind:$arg"
		else
			edits="$edits $kind:skipped"
		fi
	done
	checked=$((checked + 1))
	log="$dir/seed-$seed"
	set +e
	(cd "$dir" && timeout "$limit" "$bin" run "$cur" --device cpu --ctx 64 -p hi > "$log.out" 2> "$log.err")
	rc=$?
	set -e
	refused=$(grep -m1 -E '^(tensor )?blk\.[0-9]+\.[a-z_]+\.weight (has shape|projects) ' "$log.err" || true)
	if [ "$rc" -ne 0 ] && [ -n "$refused" ]; then
		echo "seed $seed: refused by name, edits:$edits: $refused"
	elif [ "$rc" -ne 0 ]; then
		failed=$((failed + 1))
		echo "seed $seed: exit $rc, edits:$edits"
		tail -n 3 "$log.err"
	else
		echo "seed $seed: exit 0, edits:$edits"
	fi
done

echo "edit property: $checked seeds, $failed failed, logs in $dir"
[ "$failed" -eq 0 ]
