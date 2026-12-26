# Preparing your arrays

The bench needs one thing per array: the far field of every element, exported from CST. This
page says what to export, how to name and arrange the files, and what the bench checks when it
reads them. Nothing else is needed: no element positions, no S-parameters, no CST project.

---

## What to export from CST

1. **Simulate the whole array**, with every element in place, and excite each port in turn with
   the others terminated. Each port's far field is then that element's
   [[embedded element pattern]]: it holds the coupling to its neighbours and its own port
   mismatch, as the real array has them.
2. **Add a far-field monitor at each frequency you need** (below). CST names each port's
   result `farfield (f=2400) [3]`: the frequency in MHz, then the port.
3. **Export every result**, for every port at every frequency, in one of two formats:
   - **far-field source (`.ffs`)**, recommended: it holds both field components, the frequency,
     the port's powers and the phase reference, and the bench checks all of them;
   - **ASCII far-field table (`.txt`)**: the field in V/m, or the realized gain (`Abs(Grlz)`),
     in linear units, not dB. A Gain export leaves out the port's mismatch, a Directivity export
     the losses too, so prefer the field or the realized gain. A V/m export does not record the
     power that fed the port: the bench takes CST's default 0.5 W and says so in a warning. That
     matters when you compare arrays in the same incoming signal: a wrong power then moves the array's
     levels dB for dB. Per port it cancels ([Which choice answers which question](user_guide.html#which-choice-answers-which-question)).
4. **Keep one angle grid**: θ from 0 to 180° and φ from 0 to 359° (or 360°), in 1° steps, the
   same in every file. Coarser steps blur the beam and its nulls.
5. **Keep one phase reference.** The relative phase between the elements is what carries the
   array's geometry, so every export must use the same far-field origin: leave CST's origin
   where it is for all ports and frequencies. The bench compares the `.ffs` files' `Position`
   and refuses a sweep where it moves.

**Which frequencies.** The carrier, plus enough points to cover the whole channel: the
carrier ± 10 MHz for 20 MHz Wi-Fi (± 20 and ± 40 MHz for the 40 and 80 MHz presets). At least 3
frequencies, carrier included; the examples use 5, every 5 MHz (2390 to 2410 MHz). The bench
interpolates between them ([[measured band]]) and never extrapolates past them, so a jammer
outside the swept frequencies is an error.

**Which polarization.** The `.txt` table is exported in one basis: Ludwig-3 (`Copol`, `Cross`)
or spherical (`Theta`, `Phi`). The `.ffs` file holds the field itself, so all four can be taken
from it. You name the component the receiver combines in the configuration (below).

---

## File names

- **The element:** the port number in brackets, `[3]`. Elements are ordered by it.
- **The frequency:** in MHz, in `(f=...)`, before the port: `(f=2395)`.
- CST's own names already follow both rules, and anything you add after them is ignored:

```
farfield_source_(f=2400)_[3].ffs
farfield (f=2400) [3]__my_array.txt
```

- All `.ffs` or all `.txt` in one folder, one file per element and frequency.

---

## Arranging the folders

**One folder per array, with every element at every frequency**, is all it takes. The bench
takes the carrier's files as the array's pattern and the whole folder as its frequency sweep.

```
my_array/
  farfield_source_(f=2390)_[1].ffs
  farfield_source_(f=2390)_[2].ffs
  ...
  farfield_source_(f=2400)_[1].ffs      the carrier: the array's pattern
  ...
  farfield_source_(f=2410)_[8].ffs
```

Two other layouts also work:

| Layout | When | `folder` | `sweep_folder` |
|---|---|---|---|
| One folder, every frequency | the usual case | the folder | `null` |
| Two folders: the carrier's files, and the sweep (carrier included) in a folder of its own | the layout of `examples/` | the carrier's folder | the sweep's folder |
| The carrier's files only | a quick look without a sweep | the folder | `null` |

Without a sweep, the band is a [[linear-phase band]]: each element's pattern is held at the
carrier and delayed by its fitted [[phase centre]]. That limits a null to about −33 dB at the
channel's edge, so use it for a first look only.

---

## Telling the bench

**In the app:** *Setup > Arrays*, **Add array...**, and choose the folder. Choose the
**component**. The section's title says "with sweep" when the folder holds several frequencies.
Then *Setup > Directions*, **Check**: it loads the array and checks it against your directions.

**In the configuration file:**

```
carrier_hz: 2.4e9
arrays:
  - name: my_array
    folder: D:/arrays/my_array       # every element at every frequency
    sweep_folder: null               # the folder is its own sweep
    component: Copol
```

A relative path is relative to the configuration file's folder.

Besides the files, three settings depend on the array: the component, the carrier, and a signal
direction the array actually covers: one more than 40 dB below its best direction
([[illumination]]) is refused.

---

## What the bench checks

The file names are checked as soon as the folders are set, in the note under *Setup > Arrays*; the
contents when the array loads, or with **Check files**
([Folder and sweep folder](user_guide.html#folder-and-sweep-folder)).

Loading stops with a message that names the array and what to fix when:

| Check | The message says |
|---|---|
| Every frequency has the same elements and the same angle grid | which frequency differs |
| Each `.ffs` file's frequency matches the one in its name | the file |
| Every `.ffs` file has the same phase reference (`Position`) | that the reference moved |
| The files include the carrier, and at least 3 frequencies | the frequencies found |
| A `.txt` table is in linear units, of a known kind (field, realized gain, gain, directivity), and its total column agrees with its components | that the export looks dB-scaled, that its total column is of an unknown kind, or that total and components disagree |
| With two folders: the sweep's carrier pattern equals the array folder's | wrong folder, component or export settings |
| With one folder: every file names its frequency, and no second sweep folder is set | how many files have none |
| The sweep covers the channel (the geometry check, before a run) | the sweep's range and the receiver's |

---

## Do I need S-parameters?

No. The bench uses no Touchstone (`.snp`) file, and adding one to the folder changes nothing.

**Why.** S-parameters matter when ports are driven together: in transmit, or with analog
weights, each port sees an active (scan) impedance that depends on the weights, and the scan
efficiency follows from it. Here the array receives, and the weights are applied digitally
after each element's own receiver. Every port stays terminated in its receiver whatever the
weights are, which is exactly how CST computes each embedded element pattern. Those patterns,
read as realized gain, already hold each port's own mismatch and the power coupled into its
neighbours' loads.

Two receive effects would need S-parameters, and neither is in this bench: receivers whose input
impedance differs from CST's port impedance, and receiver noise coupled between the elements.
Both also need the receivers' noise and impedance data. The bench takes the noise as independent
from element to element.

---

## Checklist

- The whole array simulated, every port excited in turn.
- Far fields at the carrier and across the channel, at least 3 frequencies; 5 MHz steps for
  20 MHz Wi-Fi.
- θ 0–180°, φ 0–359°, 1° steps, the same in every file.
- One far-field origin for every port and frequency.
- `.ffs`, or `.txt` as field (V/m) or realized gain, in linear units.
- CST's file names kept: `(f=...)` and `[port]`.
- One folder per array; added in *Setup > Arrays*, the component chosen, then **Check**.

Two CST arrays in `examples/` show both formats: irregular_array_4 (`.ffs`, Copol) and
patchs_with_monopoles (V/m `.txt`, Cross), each with a sweep over 2390–2410 MHz.

Three more are **ideal textbook arrays**, computed from closed-form patterns and not simulated in
CST: identical, lossless, matched elements half a wavelength apart, with no mutual coupling. They
hold the carrier only, so their band is a [[linear-phase band]], which for ideal elements is exact
geometry.

| Array | Elements | Component | Worth knowing |
|---|---|---|---|
| synthetic_dipole_line_8 | 8 vertical (z) half-wave dipoles on a line along x | Theta | a line cannot tell φ from −φ: a jammer at the signal's mirror direction cannot be nulled |
| synthetic_dipole_ring_8 | the same dipoles on a circle in the xy plane | Theta | no such ambiguity in azimuth; a wider beam |
| synthetic_patch_4x4 | 4 × 4 x-polarized patches facing +z (cavity model) | Copol | behind the ground plane, a mirror image of the front 20 dB down stands for a finite ground plane |

Where an ideal element's gain would be exactly zero (along a dipole's axis) the files hold −60 dB
from its peak instead: levels per port need some gain in every direction.
