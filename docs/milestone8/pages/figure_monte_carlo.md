# The Monte-Carlo check

![The Monte-Carlo check: each build's mismatch, the running average, and the formula.](figures/plot_mc.png)

## What it is for

Checking that the loading rule's formula for the [[steering mismatch]] $\varepsilon^2$ holds on
your array, at your signal direction, with your assumed errors.

## What it shows

**Monte-Carlo check** simulates 20 [[hardware build|hardware builds]] of your array with the
assumed errors (about a minute), and measures each build's mismatch toward the signal,

$$
\varepsilon^2 = 1 - \frac{\lvert\mathbf{c}^H\mathbf{t}\rvert^2}{\lVert\mathbf{c}\rVert^2\,\lVert\mathbf{t}\rVert^2}
$$

($\mathbf{c}$ the model's steering vector, $\mathbf{t}$ the build's).

- **The plot:** each build's $\varepsilon^2$ (grey dots), the average of the first *k* builds
  (orange), the formula (dashed).
- **The verdict** beside it, in colour: **Agrees** (green) when the formula and the average differ
  by 1 dB or less, **Close** (amber) up to 2 dB, **Disagrees** (red) above. Above 1 dB it suggests
  setting the loading from the average.
- **The table:** the formula; the average of the builds with its own uncertainty (± one standard
  error: 20 builds do not pin the average down exactly); the difference; the lowest and highest
  single build. Each as $\varepsilon^2$ (dB) and as the loading $L$ it gives.

## How to read it

- **The orange line settles** toward the true average as builds are added. Ending near the
  dashed line means the formula is right for the average unit.
- **Judge the difference against the uncertainty.** On the shipped configuration the formula is
  0.35 dB above the average, and the average itself is uncertain by ±0.35 dB: they agree.
- **The spread of the dots** is how far one real unit can be from the average, often several dB.
  The rule sets $L$ for the average unit.
- **What a difference costs:** $L$ grows as $\varepsilon$, the square root of $\varepsilon^2$, so
  1 dB in $\varepsilon^2$ changes $L$ by 12 %. The table gives the change.
- The validation found the formula within 0.13 to 0.51 dB of the average on 7 arrays (median
  over the directions).

## Common questions

**Are the same builds used every time?** Yes: the 20 builds of the calibration-accuracy study,
so the check is repeatable.

## Definitions

[[steering mismatch]], [[loading rule]], [[hardware build]], [[calibration error]],
[[phase RMS]], [[gain RMS]], [[pattern noise]], [[correlation length]], [[element spread]].
The formula: [Max SINR](max_sinr.html#the-loading-rule).
