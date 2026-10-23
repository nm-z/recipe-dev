#!/bin/bash
run() { name=$1; funcs=$2; RECIPE_HAND_FUNCS=$funcs bash /home/nate/codex/derive-probe/bisect.sh bisect > /home/nate/claude/var-$name.log 2>&1; }
run E1 p2p_wait,split_local_wait
run E2 p2p_publish_tagged,split_local_publish_tagged
run E3 split_return
run E4 split_local_combine
