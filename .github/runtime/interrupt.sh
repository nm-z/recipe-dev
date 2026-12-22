# Sourced by run.sh: interrupts a training of the installed program, as Ctrl-C does.
set -m
interrupt() {
	local label="$1" work="$2" stop="$3" rate="$4"
	rm -f "$work/started"
	recipe run "$here/interrupt-1155.rs" --device cpu -- "$work" train "$stop" 100000000 "$rate" >"$work/out" 2>&1 &
	local group=$!
	for _ in $(seq 120); do [ -e "$work/started" ] && break; sleep 0.5; done
	sleep 6
	kill -INT -- "-$group"
	local code=0; wait "$group" || code=$?
	echo "interrupt $label stop=$stop exit=$code bundle=$([ -e "$work/case.ogdl" ] && sha256sum "$work/case.ogdl" | cut -c1-16 || echo none)"
	recipe run "$here/interrupt-1155.rs" --device cpu -- "$work" resume | sed "s/^/interrupt $label /"
}
fresh="$(mktemp -d)"; interrupt "no-bundle-before" "$fresh" 0.0 0.0001
default="$(mktemp -d)"; interrupt "default-stop" "$default" 1.0 0.5
kept="$(mktemp -d)"
recipe run "$here/interrupt-1155.rs" --device cpu -- "$kept" train 0.0 400 0.5 | sed 's/^/interrupt better-bundle-before /'
echo "interrupt better-bundle-before bundle=$(sha256sum "$kept/case.ogdl" | cut -c1-16)"
interrupt "better-bundle-before" "$kept" 0.0 0.0000001
set +m
