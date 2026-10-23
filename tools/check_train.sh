#!/bin/sh
# Build and exercise only the owned CPU assembly trainer.
set -eu
cd "$(dirname "$0")/.."
run=examples/training/run
mkdir -p "$run"
set -x
as --64 -o "$run/train.o" src/train.s
as --64 -o "$run/main.o" tools/train_main.s
as --64 -o "$run/check.o" tools/check_train.s
ld -o "$run/train" /usr/lib/crt1.o /usr/lib/crti.o "$run/main.o" "$run/train.o" -dynamic-linker /lib64/ld-linux-x86-64.so.2 -lc -lm /usr/lib/crtn.o
ld -o "$run/check" /usr/lib/crt1.o /usr/lib/crti.o "$run/check.o" "$run/train.o" -dynamic-linker /lib64/ld-linux-x86-64.so.2 -lc -lm /usr/lib/crtn.o
set +x
sed "s@save examples/training/tiny.weights@save $run/tiny.weights@" examples/training/tiny.train > "$run/tiny.train"
timeout 10 "$run/check" "$run/tiny.train"
timeout 10 "$run/train" "$run/tiny.train"
sha256sum "$run/tiny.weights" > "$run/first.sha256"
timeout 10 "$run/train" "$run/tiny.train"
sha256sum -c "$run/first.sha256"
test "$(rg -c '^weight ' "$run/tiny.weights")" = 42
rg -q '^node 0 kind 0 input 2 output 8 offset 0$' "$run/tiny.weights"
rg -q '^node 1 kind 1 input 8 output 8 offset 24$' "$run/tiny.weights"
rg -q '^node 2 kind 0 input 8 output 2 offset 24$' "$run/tiny.weights"
# Check reverse traversal through two nonlinearities and three linear nodes.
sed 's/linear 8/linear 4\ntanh\nlinear 3/;s/epochs 80/epochs 1/' "$run/tiny.train" > "$run/deeper.train"
timeout 10 "$run/check" "$run/deeper.train"
# Exercise the maximum graph width and node count with 626 parameters.
sed 's/linear 8/linear 16\ntanh\nlinear 16\ntanh\nlinear 16\ntanh/;s/epochs 80/epochs 1/' "$run/tiny.train" > "$run/bounded.train"
timeout 10 "$run/check" "$run/bounded.train"
reject() {
    if timeout 10 "$run/train" "$run/bad.train" > "$run/rejection.log" 2>&1; then
        echo "FAIL accepted malformed input: $1"
        exit 1
    else
        status=$?
        test "$status" = 1
    fi
    echo "rejected $1 status=1"
}
# Exit status must be trainer rejection, never a timeout or crash.
for edit in 's/linear 8/linear 0/' 's/linear 8/linear 17/' 's/linear 2/linear 3/' 's/tanh/relu/' 's/epochs 80/epochs 0/' 's/epochs 80/epochs 10001/' 's/lr 0.02/lr nan/' 's/lr 0.02/lr inf/' 's/lr 0.02/lr -0.02/' 's/seed 7/seed 0/' 's/seed 7/seed 999999999999999999999999/' 's/mse/mae/' 's/recipe_train 1/recipe_train 2/' '/end/d'; do
    sed "$edit" "$run/tiny.train" > "$run/bad.train"
    reject "$edit"
done
cat "$run/tiny.train" > "$run/bad.train"
echo trailing >> "$run/bad.train"
reject trailing_tokens
sed 's/linear 8/linear 8\ntanh\ntanh\ntanh\ntanh\ntanh\ntanh\ntanh/' "$run/tiny.train" > "$run/bad.train"
reject too_many_nodes
sed "s@csv examples/training/pairs.csv@csv $run/bad.csv@" "$run/tiny.train" > "$run/bad.train"
for value in nan inf 1e309 '1,2' junk; do
    sed "2s/^0,0,0,0$/$value,0,0,0/" examples/training/pairs.csv > "$run/bad.csv"
    reject "csv_$value"
done
head -n 1 examples/training/pairs.csv > "$run/bad.csv"
reject empty_csv
head -n 1 examples/training/pairs.csv > "$run/bad.csv"
i=0
while test "$i" -lt 65; do
    echo 0,0,0,0 >> "$run/bad.csv"
    i=$((i + 1))
done
reject too_many_rows
cp examples/training/pairs.csv "$run/bad.csv"
printf '0,0,0,0\njunk\n' >> "$run/bad.csv"
reject trailing_csv_junk
# File errors and command arity.
sed 's@csv examples/training/pairs.csv@csv examples/training/no-such-file@' "$run/tiny.train" > "$run/bad.train"
reject missing_csv
sed "s@save $run/tiny.weights@save $run/no-such-directory/weights@" "$run/tiny.train" > "$run/bad.train"
reject unwritable_output
if "$run/train" > "$run/rejection.log" 2>&1; then exit 1; else test "$?" = 1; fi
if "$run/train" "$run/tiny.train" "$run/tiny.train" > "$run/rejection.log" 2>&1; then exit 1; else test "$?" = 1; fi
# Freeze the exact requested artifact after checks that use other topologies.
timeout 10 "$run/train" "$run/tiny.train"
sha256sum -c "$run/first.sha256"
echo 'PASS native training, finite differences, deterministic artifact, parser/data bounds, and file errors'
