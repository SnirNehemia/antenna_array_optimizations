"""
Static (no-Doppler) small-scale fading generator for a small room,
based on the TDL models of 3GPP TR 38.901 V19.3.0, clause 7.7.

Default setup: 4 x 4 m room, ceiling Tx, LOS -> TDL-D, K = 7 dB (InH LOS mean),
RMS delay spread = 10 ns ("very short", Table 7.7.3-1), f_D = 0.

Each call returns independent static channel realizations (block fading):
Rayleigh taps are drawn once per realization and held constant; the LOS tap
is a fixed-amplitude phasor.
"""
import numpy as np

# ---------------------------------------------------------------------------
# TR 38.901 Tables 7.7.2-1 ... 7.7.2-5: (normalized delay, power [dB])
# For TDL-D/E the first entry is the LOS (specular) component.
# ---------------------------------------------------------------------------
TDL_TABLES = {
    "A": ([0.0000, 0.3819, 0.4025, 0.5868, 0.4610, 0.5375, 0.6708, 0.5750, 0.7618,
           1.5375, 1.8978, 2.2242, 2.1718, 2.4942, 2.5119, 3.0582, 4.0810, 4.4579,
           4.5695, 4.7966, 5.0066, 5.3043, 9.6586],
          [-13.4, 0, -2.2, -4, -6, -8.2, -9.9, -10.5, -7.5, -15.9, -6.6, -16.7, -12.4,
           -15.2, -10.8, -11.3, -12.7, -16.2, -18.3, -18.9, -16.6, -19.9, -29.7]),
    "B": ([0.0000, 0.1072, 0.2155, 0.2095, 0.2870, 0.2986, 0.3752, 0.5055, 0.3681,
           0.3697, 0.5700, 0.5283, 1.1021, 1.2756, 1.5474, 1.7842, 2.0169, 2.8294,
           3.0219, 3.6187, 4.1067, 4.2790, 4.7834],
          [0, -2.2, -4, -3.2, -9.8, -1.2, -3.4, -5.2, -7.6, -3, -8.9, -9, -4.8, -5.7,
           -7.5, -1.9, -7.6, -12.2, -9.8, -11.4, -14.9, -9.2, -11.3]),
    "C": ([0, 0.2099, 0.2219, 0.2329, 0.2176, 0.6366, 0.6448, 0.6560, 0.6584, 0.7935,
           0.8213, 0.9336, 1.2285, 1.3083, 2.1704, 2.7105, 4.2589, 4.6003, 5.4902,
           5.6077, 6.3065, 6.6374, 7.0427, 8.6523],
          [-4.4, -1.2, -3.5, -5.2, -2.5, 0, -2.2, -3.9, -7.4, -7.1, -10.7, -11.1, -5.1,
           -6.8, -8.7, -13.2, -13.9, -13.9, -15.8, -17.1, -16, -15.7, -21.6, -22.8]),
    "D": ([0, 0, 0.035, 0.612, 1.363, 1.405, 1.804, 2.596, 1.775, 4.042, 7.937, 9.424,
           9.708, 12.525],
          [-0.2, -13.5, -18.8, -21, -22.8, -17.9, -20.1, -21.9, -22.9, -27.8, -23.6,
           -24.8, -30.0, -27.7]),
    "E": ([0, 0, 0.5133, 0.5440, 0.5630, 0.5440, 0.7112, 1.9092, 1.9293, 1.9589,
           2.6426, 3.7136, 5.4524, 12.0034, 20.6519],
          [-0.03, -22.03, -15.8, -18.1, -19.8, -22.9, -22.4, -18.6, -20.8, -22.6, -22.3,
           -25.6, -20.2, -29.8, -29.2]),
}
LOS_MODELS = ("D", "E")


def _rms_ds(delays, p_lin):
    w = p_lin / p_lin.sum()
    mean = np.sum(w * delays)
    return np.sqrt(np.sum(w * (delays - mean) ** 2))


def tdl_profile(model="D", ds_ns=10.0, k_db=7.0, max_delay_ns=None):
    """
    Build the deterministic power-delay profile (PDP).

    model        : 'A'|'B'|'C' (NLOS) or 'D'|'E' (LOS)
    ds_ns        : desired RMS delay spread [ns]            (Eq. 7.7-1)
    k_db         : desired K-factor [dB], LOS models only;  (Clause 7.7.6)
                   None keeps the table value
    max_delay_ns : optional truncation of late taps (renormalised afterwards)

    Returns (delays_ns, powers_lin, is_los) with total power = 1.
    """
    model = model.upper()
    d = np.asarray(TDL_TABLES[model][0], float)
    p = np.asarray(TDL_TABLES[model][1], float)
    is_los = np.zeros(d.size, bool)

    if model in LOS_MODELS:
        is_los[0] = True
        if k_db is not None:
            # Eq. 7.7.6-2: model K-factor (LOS power vs. all Rayleigh taps)
            k_model = p[0] - 10 * np.log10(np.sum(10 ** (p[1:] / 10)))
            # Eq. 7.7.6-1: rescale Rayleigh taps
            p[1:] = p[1:] - k_db + k_model
        # re-normalise delays to DS = 1 after the K-factor change
        d = d / _rms_ds(d, 10 ** (p / 10))

    delays_ns = d * ds_ns                      # Eq. 7.7-1
    p_lin = 10 ** (p / 10)

    if max_delay_ns is not None:
        keep = delays_ns <= max_delay_ns
        delays_ns, p_lin, is_los = delays_ns[keep], p_lin[keep], is_los[keep]

    p_lin = p_lin / p_lin.sum()
    return delays_ns, p_lin, is_los


def generate_room_channel(n_real=1000, fs_hz=100e6, model="D", ds_ns=10.0,
                          k_db=7.0, n_taps=None, los_phase="random",
                          max_delay_ns=None, interp="sinc", seed=None):
    """
    Generate static (f_D = 0) channel impulse responses.

    n_real    : number of independent realizations (e.g. receiver positions)
    fs_hz     : simulation sample rate [Hz]
    los_phase : 'random' (uniform per realization) or a fixed value [rad]
    n_taps    : output length in samples (default: covers profile + sinc tails)
    interp    : 'sinc'  - band-limited fractional-delay interpolation
                'nearest' - add each tap to the nearest sample bin
    Returns   : h, shape (n_real, n_taps), complex; E{sum|h|^2} = 1
    """
    rng = np.random.default_rng(seed)
    tau_ns, p, is_los = tdl_profile(model, ds_ns, k_db, max_delay_ns)
    tau_s = tau_ns * 1e-9 * fs_hz                   # delays in samples
    L = len(tau_s)

    # Per-tap complex gains, constant within a realization (no Doppler)
    g = np.sqrt(p / 2) * (rng.standard_normal((n_real, L))
                          + 1j * rng.standard_normal((n_real, L)))
    if is_los.any():
        phi = (rng.uniform(0, 2 * np.pi, n_real) if los_phase == "random"
               else np.full(n_real, float(los_phase)))
        g[:, is_los] = np.sqrt(p[is_los]) * np.exp(1j * phi)[:, None]

    pad = 8 if interp == "sinc" else 0
    if n_taps is None:
        n_taps = int(np.ceil(tau_s.max())) + 1 + 2 * pad
    n = np.arange(n_taps) - pad                     # allow pre-cursor sinc taps

    if interp == "sinc":
        basis = np.sinc(n[None, :] - tau_s[:, None])        # (L, n_taps)
    else:
        basis = np.zeros((L, n_taps))
        idx = np.clip(np.round(tau_s).astype(int) + pad, 0, n_taps - 1)
        basis[np.arange(L), idx] = 1.0
    return g @ basis


def frequency_response(n_real=1000, f_hz=None, model="D", ds_ns=10.0, k_db=7.0,
                       los_phase="random", max_delay_ns=None, seed=None):
    """
    Exact static frequency response H(f) = sum_l g_l exp(-j 2 pi f tau_l),
    f_hz relative to the carrier (e.g. OFDM subcarrier offsets).
    Returns H, shape (n_real, len(f_hz)).
    """
    rng = np.random.default_rng(seed)
    if f_hz is None:
        f_hz = np.linspace(-50e6, 50e6, 1024)
    tau_ns, p, is_los = tdl_profile(model, ds_ns, k_db, max_delay_ns)
    L = len(tau_ns)
    g = np.sqrt(p / 2) * (rng.standard_normal((n_real, L))
                          + 1j * rng.standard_normal((n_real, L)))
    if is_los.any():
        phi = (rng.uniform(0, 2 * np.pi, n_real) if los_phase == "random"
               else np.full(n_real, float(los_phase)))
        g[:, is_los] = np.sqrt(p[is_los]) * np.exp(1j * phi)[:, None]
    return g @ np.exp(-2j * np.pi * np.outer(tau_ns * 1e-9, f_hz))


if __name__ == "__main__":
    d, p, los = tdl_profile("D", ds_ns=10, k_db=7)
    print("TDL-D, K = 7 dB, DS = 10 ns")
    print(f"{'delay [ns]':>11} {'power [dB]':>11}  type")
    for tau, pw, l in zip(d, p, los):
        print(f"{tau:11.2f} {10*np.log10(pw):11.1f}  {'LOS' if l else 'Rayleigh'}")
    print(f"check: RMS DS = {_rms_ds(d, p):.2f} ns, "
          f"K = {10*np.log10(p[los].sum()/p[~los].sum()):.2f} dB")

    h = generate_room_channel(n_real=20000, fs_hz=200e6, seed=1)
    print(f"mean channel energy = {np.mean(np.sum(abs(h)**2, 1)):.3f}")

    # Frequency correlation R(df) = sum_l p_l exp(-j 2 pi df tau_l)
    df = np.linspace(0, 200e6, 2001)
    R_all = np.abs(np.exp(-2j*np.pi*np.outer(df, d*1e-9)) @ p)
    pd = p[~los] / p[~los].sum()
    R_dif = np.abs(np.exp(-2j*np.pi*np.outer(df, d[~los]*1e-9)) @ pd)
    print(f"diffuse-part 50% coherence bandwidth ~ {df[np.argmax(R_dif < 0.5)]/1e6:.0f} MHz")
    print(f"full-channel |R| stays >= {R_all.min():.2f} up to 200 MHz (LOS-dominated)")
