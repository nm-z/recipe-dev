#!/usr/bin/bash
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
make build/flash-emit
mkdir -p build/issue8
build/flash-emit build/issue8/device-source.ptx 52
# This checks source-level contracts only. It never loads a CUDA driver,
# compiles PTX for a device, launches a kernel, or establishes device behavior.
perl - build/issue8/device-source.ptx <<'PERL'
use strict;
use warnings;
open my $f, '<', $ARGV[0] or die $!;
local $/;
my $s = <$f>;
close $f;
$s =~ s{//[^\n]*}{}g;
my %arity;
my $functions = 0;
while ($s =~ /\.(?:func\s*(?:\([^)]*\))?\s+|entry\s+)(\w+)\s*\((.*?)\)\s*\{/sg) {
    my ($name, $args) = ($1, $2);
    die "duplicate device symbol $name\n" if exists $arity{$name};
    $arity{$name} = () = $args =~ /\.param\b/g;
    my $start = pos($s) - 1;
    my ($at, $level) = ($start + 1, 1);
    while ($at < length($s) && $level) {
        my $c = substr($s, $at++, 1);
        $level++ if $c eq '{';
        $level-- if $c eq '}';
    }
    die "unclosed function $name\n" if $level;
    my $body = substr($s, $start, $at - $start);
    my %registers;
    while ($body =~ /\.reg\s+\.\w+\s+([^;]+);/g) {
        my $decl = $1;
        while ($decl =~ /%(\w+)(?:<(\d+)>)?/g) {
            my ($prefix, $count) = ($1, $2);
            if (defined $count) {
                $registers{"$prefix$_"} = 1 for 0..$count-1;
            } else {
                $registers{$prefix} = 1;
            }
        }
    }
    $body =~ s/\.reg\s+\.\w+\s+[^;]+;//g;
    while ($body =~ /%(\w+)(?![\w.])/g) {
        my $reg = $1;
        next if $reg =~ /^(tid|ntid|ctaid|nctaid|laneid|warpid|clock64)$/;
        die "undeclared device register $name %$reg\n" unless $registers{$reg};
    }
    $functions++;
}
my $calls = 0;
while ($s =~ /\bcall(?:\.uni)?\s+(?:\([^)]*\)\s*,\s*)?(\w+)\s*,\s*\(([^)]*)\)/sg) {
    my ($name, $args) = ($1, $2);
    die "undefined device function $name\n" unless exists $arity{$name};
    $args =~ s/\s+//g;
    my $n = length($args) ? scalar(split /,/, $args) : 0;
    die "device arity $name: got$n expected$arity{$name}\n" if $n != $arity{$name};
    $calls++;
}
my $depth = 0;
for my $c (split //, $s) {
    $depth++ if $c eq '{';
    $depth-- if $c eq '}';
    die "device braces close early\n" if $depth < 0;
}
die "unclosed device braces\n" if $depth;
for my $name (qw(flash_weight flash_dot_run flash_quant_row flash_gdn_head flash_d_gdn flash_d_norm flash_d_rms flash_d_l2 flash_d_silu_mul flash_d_sigmoid flash_d_hc_reduce flash_d_hc_combine flash_d_hc_activation flash_d_add flash_d_mul flash_d_delta_gates flash_d_ple_hash flash_d_ple_gate flash_d_ple_conv flash_d_rope flash_d_kv_append flash_d_attention flash_d_dense_step_row flash_d_dense_full_row flash_d_argmax flash_d_router_select flash_d_state_keep flash_d_state_restore flash_d_state_discard)) {
    die "missing device primitive $name\n" unless exists $arity{$name};
}
for my $name (qw(dense_plain_rows flash_attention_key_step flash_attention_value_step)) {
    die "missing selected dense/attention symbol $name\n" unless exists $arity{$name};
}
my %contract = (
    dense_plain_rows => 6,
    flash_d_dense_step_row => 6,
    flash_d_dense_full_row => 7,
    flash_d_attention => 14,
    flash_d_mul => 4,
    flash_d_state_keep => 6,
    flash_d_state_restore => 6,
    flash_d_state_discard => 1,
);
for my $name (sort keys %contract) {
    die "changed native interface $name\n" if $arity{$name} != $contract{$name};
}
print "PASS device source contracts symbols=".scalar(keys %arity)." calls=$calls register_scopes=$functions braces=balanced device_execution=held\n";
PERL
