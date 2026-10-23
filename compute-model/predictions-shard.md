# Compute model per format

SASS comes from cached artifact.cubin files. Compute time uses the first decode window and phase-clock delta (chunk minus staged). The fit uses alternate nodes per format; the remaining nodes are held out. Split-region rows or terms are reduced by the die count. The M60 model uses 4 schedulers, 16 workgroups, 16 waves, 32 output lanes, and 1,174 MHz. The fit uses the median SASS count when cached cubins differ.

| Format | Weights per unit | SASS instructions per unit | I2F per unit | Measured us per unit | Fitted eta | Held-out median error | Train/test nodes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| q4k | 256 | 1430-1431 | 272 | 6.9120 | 0.942 | 26.1% | 51/49 |
| q5k | 256 | 2013 | 272 | 19.4560 | 0.627 | 62.3% | 10/8 |
| q6k | 256 | 1981-1982 | 272 | 17.7006 | 0.366 | 4.2% | 11/9 |
| q8_0 | 32 | 269 | 64 | 2.8160 | 0.244 | 67.6% | 12/10 |
| iq1s | 256 | 1995-1999 | 264 | 7.0144 | 1.133 | 57.4% | 62/62 |
| iq2xxs | 256 | 2366-2372 | 264 | 13.3120 | 0.696 | 59.2% | 18/18 |
| iq2xs | 256 | 2349-2355 | 272 | 7.2064 | 1.100 | 5.8% | 6/4 |
| iq3xxs | 256 | 2300-2307 | 264 | 33.2800 | 0.237 | 24.7% | 4/2 |
| iq4nl | 32 | 730-743 | 63 | 2.9064 | 1.253 | 47.6% | 2/2 |
| f32 | 1 | 119-130 | 0 | 0.2016 | 4.931 | 65.6% | 8/8 |

Supported held-out nodes: 164/182; median absolute percentage error: 48.4%; threshold: 25%.
Phase nodes without a matching shape: 1; non-packed phases: 528; mixed-format nodes: 40; mixed nodes without a valid row split: 14.
Cached artifact variants: q4k=4, q5k=2, q6k=2, q8_0=2, iq1s=4, iq2xxs=4, iq4nl=2, f32=4, iq2xs=2, iq3xxs=2.
