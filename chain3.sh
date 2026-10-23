#!/bin/bash
export RECIPE_HAND=p2p,transport,mtp
RECIPE_HAND_FUNCS=split_main_forward bash /home/nate/codex/derive-probe/bisect.sh bisect > /home/nate/claude/var-H1.log 2>&1
RECIPE_HAND_FUNCS=split_grid,split_mv,split_route_count,split_expert_layer,split_dense_typed,split_dense_layer,split_dense_forward,expert_split_worker bash /home/nate/codex/derive-probe/bisect.sh bisect > /home/nate/claude/var-H2.log 2>&1
