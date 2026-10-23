#!/usr/bin/env bash
set -euo pipefail

fixture=tests/fixtures/cpu-qwen
expected="$fixture/expected.ids"
log=build/cpu-public.log
exit_file=build/cpu-public.exit

if [[ ${1-} == --compare ]]; then
    [[ $# == 4 ]] || exit 2
    log=$2
    expected=$3
    exit_file=$4
else
    [[ $# == 1 && -f $1 ]] || {
        echo 'usage: check_cpu_qwen.sh MODEL.gguf | --compare LOG EXPECTED.ids EXIT_FILE' >&2
        exit 2
    }
    # The public command writes and loads its assembly module and checks every
    # final logit for finiteness before returning success.
    if ./recipe cpu "$1" "$fixture/prompt.ids" 24 build/cpu-public.so > "$log" 2>&1; then
        status=0
    else
        status=$?
    fi
    printf '%s\n' "$status" > "$exit_file"
fi

[[ $(cat "$exit_file") == 0 ]]
[[ $(rg -c '^ids=' "$log") == 1 ]]
sed -n 's/^ids=//p' "$log" | tr -d '[:space:]' > build/cpu-actual.ids
tr -d '[:space:]' < "$expected" > build/cpu-expected.ids
cmp build/cpu-expected.ids build/cpu-actual.ids
rg -q '^backend=cpu prompt_tokens=40 generated_ids=24 position=63 finite_logits=151936 vocabulary=151936 ' "$log"
cat "$log"
echo 'Qwen CPU greedy IDs: PASS (24 IDs, fixed offline prompt and CPU reference)'
