# The byte ranges of shard 2 that the first layer, the per-layer embedding of layer 1 and the output head read, and
# the addressed table rows: NAME START LENGTH.
BEGIN {
	print "header 0 37696"
	print "head 37696 364584960"
	for (i = 0; i < 4; i++) { size = 1223588736 / 4; print "layer0-" i, 29164760896 + i * size, size }
	print "ple 31345164992 35102720"
}
{ for (i = 1; i <= NF; i++) if (!seen[$i]++) print "row-" $i, 364622656 + $i * 90, 90 }
