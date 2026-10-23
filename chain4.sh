#!/bin/bash
export RECIPE_HAND=p2p,transport,mtp
RECIPE_HAND_FUNCS=split_grid,split_mv,split_route_count,split_dense_typed,split_dense_layer,split_dense_forward,expert_split_worker,split_main_forward bash /home/nate/codex/derive-probe/bisect.sh bisect > /home/nate/claude/var-I1.log 2>&1
