#!/bin/bash
# Run branch of issue #674, never merged. The program for an NVIDIA card with its compilers hidden, and the saved
# and bound models before and after the persistent windows of #996 and before and after this change.
set -uo pipefail
base=e872fcc00f29e952d84527fb00fbb297a36b274b
before=c723bf5a12a875cd464306fffb78b59743cfcad4
after=7a8fa54c2963eb41a465e654d42530e7f6bd0d19
here=$(cd "$(dirname "$0")" && pwd)
top=$PWD
out=$top/evidence
mkdir -p "$out"
note() { echo "== $(date +%T) $*"; }
take() { mkdir -p "/tmp/$1" && curl -fsSL --retry 5 "https://codeload.github.com/nm-z/recipe-dev/tar.gz/$1" | tar -xz -C "/tmp/$1" --strip-components=1 --exclude='*/data/*'; }
for name in base before after; do
	note "build $name"
	take "${!name}" && ( cd "/tmp/${!name}" && cargo build --release --lib --bin recipe --target-dir "/tmp/target-$name" ) > "$out/build-$name.log" 2>&1; echo "exit $?"
done
mkdir -p /tmp/target-this && ln -sfn "$top/target/release" /tmp/target-this/release
sed -n '/^fn gguf_text/,/^}/p; /^fn write_stepper_checkpoint/,/^}/p' "$here/suite.rs" > "$here/fixture.rs"
reason() { grep -aA2 panicked "$1" | sed -n 2p | cut -c1-220; }
compare() { cmp -s "$1" "$2" && echo "$3: every byte equal, $(wc -l < "$1") values" || { echo "$3: differ"; /tmp/target-this/release/recipe run "$here/models.rs" --device cpu -- compare "$1" "$2" 2>&1 | tail -1; }; }
note "saved models"
for name in conv attention delta dconv ngram; do
	for pair in 'before after' 'base this'; do
		read -r old new <<< "$pair"
		mkdir -p "/tmp/models-$old"
		"/tmp/target-$old/release/recipe" run "$here/models.rs" --device cpu -- save $name "/tmp/models-$old" > "$out/models-$name-$old-save.log" 2>&1 || { echo "$name: $old cannot save it: $(reason "$out/models-$name-$old-save.log")"; continue; }
		script=$here/models.rs; [ $name = ngram ] && script=$here/ngram.rs
		# The library before #996 opens no GGUF file through its public interface.
		[ $name = ngram ] && [ $old = before ] && { echo "ngram: Gguf::open is private before #996"; continue; }
		for which in $old $new; do
			"/tmp/target-$which/release/recipe" run "$script" --device cpu -- infer $name "/tmp/models-$old" "$out/models-$name-$which.txt" > "$out/models-$name-$which.log" 2>&1 || echo "$name $which: $(reason "$out/models-$name-$which.log")"
		done
		compare "$out/models-$name-$old.txt" "$out/models-$name-$new.txt" "$name $old $new"
	done
done
note "models bound to a file"
printf 'abbaabab' > /tmp/prompt.txt
export RNJ_PROMPT_FILE=/tmp/prompt.txt RNJ_RAW_PROMPT=1 RECIPE_CONTEXT=32
for name in embed attention; do
	for which in before after base this; do
		"/tmp/target-$which/release/recipe" run "$here/bound.rs" --device cpu --ctx 32 -- $name "$out/bound-$name-$which.txt" > "$out/bound-$name-$which.log" 2>&1 && grep -a '^prompt' "$out/bound-$name-$which.log" | sed "s/^/$name $which: /" || echo "$name $which: $(reason "$out/bound-$name-$which.log")"
	done
	compare "$out/bound-$name-before.txt" "$out/bound-$name-after.txt" "bound $name before after"
	compare "$out/bound-$name-base.txt" "$out/bound-$name-this.txt" "bound $name base this"
done
unset RNJ_PROMPT_FILE RNJ_RAW_PROMPT RECIPE_CONTEXT
note "the card program"
bash "$here/card.sh"; echo "exit $?"
note end
exit 0
