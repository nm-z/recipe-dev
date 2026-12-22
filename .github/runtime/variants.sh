# Sourced by the run scripts of issue #1047: builds kv-turboquant at every width of $1 at once, into builds[WIDTH], and runs its suite check.
declare -A builds=()
variants() {
	local bits jobs=()
	for bits in $1; do
		mkdir -p "$work/source-$bits" "$work/suite-$bits"
		tar -C "$source" --exclude=./target --exclude=./data --exclude=./.git -cf - . | tar -C "$work/source-$bits" -xf -
		sed -i "s/^kv-turboquant-bits = .*/kv-turboquant-bits = $bits/" "$work/source-$bits/Cargo.toml"
		(cd "$work/source-$bits" && cargo build --release --lib --bin recipe --features kv-turboquant > "$work/build-$bits.log" 2>&1) & jobs+=($!)
		builds[$bits]=$work/source-$bits/target/release/recipe
	done
	for job in "${jobs[@]}"; do wait "$job" || { tail -30 "$work"/build-*.log; exit 1; }; done
	for bits in $1; do
		RECIPE_FORCE_CPU=1 RECIPE_SUITE_GROUP=kv-turboquant RECIPE_SUITE_ROOT=$here RECIPE_SUITE_WORK=$work/suite-$bits RECIPE_EVIDENCE=$work/suite-$bits/evidence.json \
			"${builds[$bits]}" "$here/suite.rs" 2>&1 | grep 'turboquant_attention\|panicked\|^error\|KV TURBO' | sed "s/^/$bits bits: /"
	done
}
