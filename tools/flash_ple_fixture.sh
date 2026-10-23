#!/usr/bin/bash
set -euo pipefail
# Bash arithmetic wraps products to 64 bits. Correct negative remainders to
# unsigned remainders independently from the production div instruction.
tokens=(1 2 248044 3 4 5 6 7 248044 8 9 10)
mult=(23703573157769 20109073645365 8052911324071)
vocab=(20000003 20000023 20000033 20000047 20000059 20000063 20000069 20000077 20000081 20000093 20000107 20000147 20000153 20000159 20000161 20000171)
offsets=(0 20000003 40000026 60000059 80000106 100000165 120000228 140000297 160000374 180000455 200000548 220000655 240000802 260000955 280001114 300001275)
for ((pos=0;pos<12;pos++)); do
    c0=${tokens[pos]}
    c1=248044
    c2=248044
    if ((pos>0)); then
        c1=${tokens[pos-1]}
        if ((pos>1 && c1!=248044)); then c2=${tokens[pos-2]}; fi
    fi
    mixed2=$(((c0*mult[0])^(c1*mult[1])))
    mixed3=$((mixed2^(c2*mult[2])))
    printf '.quad '
    for ((h=0;h<16;h++)); do
        mixed=$mixed2
        if ((h>=8)); then mixed=$mixed3; fi
        modulus=${vocab[h]}
        remainder=$((mixed%modulus))
        if ((mixed<0)); then
            two64mod=$(((9223372036854775807%modulus*2+2)%modulus))
            remainder=$(((remainder+two64mod)%modulus))
        fi
        if ((remainder<0)); then remainder=$((remainder+modulus)); fi
        if ((h>0)); then printf ','; fi
        printf '%s' "$((remainder+offsets[h]))"
    done
    printf '\n'
done
