#!/usr/bin/env bash
# Run branch, never merged: trains over two processors, this container's own and the
# same machine reached through the device worker protocol over SSH.
set -euo pipefail
pacman -S --noconfirm --needed openssh >/dev/null
home="$(getent passwd "$(id -u)" | cut -d: -f6)"
install -d -m 700 "$home/.ssh"
ssh-keygen -A >/dev/null
ssh-keygen -q -t ed25519 -N '' -f "$home/.ssh/id_ed25519"
cat "$home/.ssh/id_ed25519.pub" >> "$home/.ssh/authorized_keys"
chmod 600 "$home/.ssh/authorized_keys"
printf 'Host localhost\n\tStrictHostKeyChecking accept-new\n' > "$home/.ssh/config"
chmod 600 "$home/.ssh/config"
/usr/bin/sshd
ssh -o BatchMode=yes localhost true
mkdir -p work-sharded evidence
RECIPE_DEVICE=cpu.localhost:cpu RECIPE_SUITE_GROUP=sharded \
	RECIPE_SUITE_ROOT="$GITHUB_WORKSPACE/controller/.github/runtime" \
	RECIPE_SUITE_WORK="$PWD/work-sharded" RECIPE_EVIDENCE="$PWD/evidence/sharded.json" \
	./target/release/recipe "$GITHUB_WORKSPACE/controller/.github/runtime/suite.rs" || echo "sharded exit $?"
RECIPE_FORCE_CPU=1 RECIPE_SUITE_ROOT="$GITHUB_WORKSPACE/controller/.github/runtime" RECIPE_SUITE_WORK="$PWD/work-sharded" \
	./target/release/recipe "$GITHUB_WORKSPACE/controller/.github/runtime/narrow-diagnosis.rs" || echo "diagnosis exit $?"
echo "run branch: both parts ended, the suite itself runs on the change branch"
exit 1
