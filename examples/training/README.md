# Native CPU training

`train_main(argv_pointer, path_count)` accepts a pointer to a vector containing exactly one script path and returns 0 on success or 1 on rejection. `train_check` has the same interface and checks initial gradients without training or saving. The implementation is non-reentrant. The standalone entry points use the libc startup files and link only libc and libm. The lead owns dispatcher and Makefile integration.

Run `tools/check_train.sh` from the checkout. It builds with GNU `as` and `ld`, checks gradients using central finite differences, trains the exact CSV fixture for 80 epochs, verifies deterministic weights, and rejects malformed inputs. Generated test artifacts stay in `examples/training/run/`.

## Script format

Scripts contain whitespace-separated tokens, with no comments. Paths cannot contain whitespace and resolve relative to the process working directory. Tokens are limited to 255 bytes.

```text
recipe_train 1
input 2
linear 8
tanh
linear 2
mse
csv examples/training/pairs.csv
epochs 80
lr 0.02
seed 7
save examples/training/tiny.weights
end
```

The grammar requires this order. The node sequence supports `linear WIDTH` and `tanh`, followed by `mse`. There must be at least one linear node. Input and final output widths are exactly 2. Intermediate widths are 1 through 16; the graph has at most 8 nodes and 2,048 parameters. Epochs are 1 through 10,000, learning rate is finite and in (0, 1], and seed is an integer from 1 through 1,000,000. Additional tokens after `end` are rejected.

CSV data has the exact header `x0,x1,y0,y1` followed by 1 through 64 rows of four finite binary64 values. Blank lines, extra fields, overlong lines, and trailing nonnumeric data are rejected. The header must end with LF; the last data row may omit its LF.

## Math and initialization

Each linear node computes `y[o] = bias[o] + sum_i weight[o,i] * x[i]`. Each tanh node applies libc/libm `tanh`. The batch loss is `sum_rows,sum_outputs (prediction-target)^2 / (rows*2)`. The reverse pass seeds output deltas with `(prediction-target)/rows`, traverses all nodes in reverse order, and accumulates full-batch parameter gradients.

The 32-bit LCG updates `state = (1664525*state + 1013904223) mod 2^32`. Parameters consume one sample in artifact order, mapped to `state/2^32 - 0.5`. Bias slots consume samples and then become zero. No external trainer, random source, GPU, or model file is used.

AdamW uses beta1 0.9, beta2 0.999, epsilon 1e-8, and decoupled weight decay 0.01 applied to all parameters, including biases. Moments start at zero. Each epoch computes one full-batch update with bias-corrected moments, then evaluates the updated batch. The reported initial loss is before any update; the final loss is after exactly the requested number of updates. Computation and saved weights use binary64.

The finite-difference checker perturbs every parameter by plus and minus 1e-6, independently computes the scalar loss at both points, and compares their central difference with the reverse-mode gradient at initialization. It requires a finite absolute error of at most 1e-6. The tests cover the requested graph, a deeper graph, and the maximum width with eight nodes.

## Weight artifact

The text artifact begins with `recipe_weights 1`, `input 2`, node count, and parameter count. Each node line contains its zero-based index, kind (`0` for linear, `1` for tanh), input width, output width, and parameter offset. Each `weight INDEX VALUE` line contains an actual trained parameter printed with 17 significant decimal digits.

For each linear node, parameters are output-major: all input weights for output 0, its bias, then the weights and bias for output 1, and so on. Tanh nodes have no parameters. Topology and parameter offsets allow the saved weights to be interpreted without the training script. The artifact is a native training format, not GGUF.
