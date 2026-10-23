# Compute model per format

SASS comes from cached artifact.cubin files. Compute time uses the first decode window and phase-clock delta (chunk minus staged). The fit uses alternate nodes per format; the remaining nodes are held out. The M60 model uses 4 schedulers, 16 workgroups, 16 waves, 32 output lanes, and 1,174 MHz. The fit uses the median SASS count when cached cubins differ.

| Format | Weights per unit | SASS instructions per unit | I2F per unit | Measured us per unit | Fitted eta | Held-out median error | Train/test nodes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| q4k | 256 | 1430-1431 | 272 | 6.9120 | 0.942 | 26.1% | 51/49 |
| q5k | 256 | 2013 | 272 | 12.4928 | 0.926 | 56.9% | 10/8 |
| q6k | 256 | 1981-1982 | 272 | 17.6274 | 0.409 | 6.8% | 11/9 |
| q8_0 | 32 | 269 | 64 | 2.7136 | 0.298 | 66.9% | 12/10 |
| iq1s | 256 | 1995-1999 | 264 | 4.1306 | 1.729 | 55.3% | 62/62 |
| iq2xxs | 256 | 2366-2372 | 264 | 7.1040 | 1.168 | 51.4% | 18/18 |
| iq2xs | 256 | 2349-2355 | 272 | 3.8272 | 2.200 | 17.0% | 6/4 |
| iq3xxs | 256 | 2300-2307 | 264 | 16.6400 | 0.473 | 24.7% | 4/2 |
| iq4nl | 32 | 730-743 | 63 | 1.4749 | 2.469 | 47.6% | 2/2 |
| f32 | 1 | 119-130 | 0 | 0.2016 | 4.931 | 65.6% | 8/8 |

Supported held-out nodes: 96/182; median absolute percentage error: 34.7%; threshold: 25%.
Phase nodes without a matching weighted shape: 529; mixed-format nodes: 40; mixed nodes without a valid row split: 14.
Cached artifact variants: q4k=4, q5k=2, q6k=2, q8_0=2, iq1s=4, iq2xxs=4, iq4nl=2, f32=4, iq2xs=2, iq3xxs=2.
