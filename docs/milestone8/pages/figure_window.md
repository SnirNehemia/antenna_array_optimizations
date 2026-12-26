# The loading window

![The loading window for irregular_array_4, signal at θ = 30°, φ = 0°, SNR 20 dB.](figures/plot_window.png)

## What it is for

Checking that max SINR's [[diagonal loading]] sits where it must: above the [[signal cancellation]]
level, or max SINR cancels the signal; below the jammer, or it does not null the jammer.

## What it shows

Against the [[JNR]] per port (across), in dB over the [[noise floor]] (up):

- **red:** the jammer's eigenvalue, $N\cdot\text{JNR}$: how far the jammer stands above the noise
  in the array's covariance ($N$ elements);
- **green:** the signal cancellation level, $\varepsilon N\,\text{SNR}$,
  at the SNR typed in **actual SNR**. A loading at this level costs about 3 dB of signal, a
  lighter one more, because the hardware differs from the model by the [[steering mismatch]]
  $\varepsilon^2$;
- **orange, dashed:** the loading, $1 + L$ (the noise floor plus $L$);
- **shaded:** the [[loading window]], the JNRs where the jammer stands above both.

## The controls (left of the plot)

- **The assumed errors** (phase RMS, gain RMS, pattern noise and its correlation length): the
  calibration accuracy you expect of your units, not the simulated truth (**Copy from Setup**
  copies the simulated values).
- **SNR top:** the highest SNR you expect: the [[loading rule]] sets $L$ for it.
- **actual SNR:** the SNR the green line and the [estimated loss](figure_loss.html) are drawn
  at. It is not saved in the configuration.
- Both SNRs are as Setup > Power refers them. With *isotropic*, the array's mean element gain toward the
  signal is added, and the plot is drawn at the SNR per port that gives.
- **Compute** draws the window; **Use this L** writes $L$ into Setup > Methods.

## How to read it

- **The rule** puts $L = \varepsilon N\,\text{SNR}_{\text{top}}$: the orange line sits on the
  green line when the actual SNR is the SNR top. That is the lowest loading that keeps the
  signal, the window's lower edge.
- **Where red is above orange**, max SINR nulls the jammer. Left of the crossing the jammer is
  below the loading: it is not nulled, but it is also weak.
- **Green above orange** (an actual SNR above the SNR top): max SINR starts cancelling the
  signal. Raise the SNR top.
- **A small window** (orange high up) means max SINR needs a strong jammer to null it: large
  errors or a high SNR top push the loading up. Gap MVDR has no such window: it learns no signal.

## Definitions

[[diagonal loading]], [[loading window]], [[loading rule]], [[steering mismatch]],
[[element spread]], [[noise floor]], [[JNR]], [[port SNR]], [[calibration error]]. The
reasoning: [Max SINR](max_sinr.html#the-loading-window).
