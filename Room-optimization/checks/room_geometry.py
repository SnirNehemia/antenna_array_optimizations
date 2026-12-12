"""
Reproduces the room-geometry and link-budget numbers quoted in
../request_analysis.md and ../room_optimization_proposal.html.

A check script, not part of any implementation. The customer's geometry:
4 x 4 x 3 m room, access point (AP) at the ceiling centre (3 m), user device
at 1 m. The array is on the DEVICE, so what matters is where the paths ARRIVE
from: first-order specular images of the AP in the floor and the four walls
(the AP is on the ceiling, so its ceiling image coincides with it).
Angles follow TR 38.901 clause 7.1, in the room frame: zenith 0 = straight
up (from the ceiling), 180 = straight down (from the floor). Reflection losses
are not applied. The device's own orientation is not modelled here.

Run:  python -I checks/room_geometry.py
"""
import numpy as np

C = 299792458.0
ROOM_X, ROOM_Y = 4.0, 4.0
AP = np.array([2.0, 2.0, 3.0])
DEVICE_HEIGHT = 1.0
CARRIER_GHZ = 2.4


def zenith_deg(v):
    return np.degrees(np.arccos(v[2] / np.linalg.norm(v)))


def azimuth_deg(v):
    return np.degrees(np.arctan2(v[1], v[0]))


def ap_images():
    """First-order images of the AP in the floor and the four walls."""
    return {"floor":    AP * [1, 1, -1],
            "wall x=0": AP * [-1, 1, 1],
            "wall x=4": np.array([2 * ROOM_X - AP[0], AP[1], AP[2]]),
            "wall y=0": AP * [1, -1, 1],
            "wall y=4": np.array([AP[0], 2 * ROOM_Y - AP[1], AP[2]])}


# --- arrival angles over the whole room --------------------------------------
grid = np.linspace(0.05, 3.95, 79)
los, wall, floor = [], [], []
for x in grid:
    for y in grid:
        dev = np.array([x, y, DEVICE_HEIGHT])
        los.append(zenith_deg(AP - dev))
        for name, img in ap_images().items():
            (floor if name == "floor" else wall).append(zenith_deg(img - dev))
los, wall, floor = map(np.array, (los, wall, floor))
print("ARRIVAL zenith at the device (0 = from straight above):")
print(f"  LOS   {los.min():6.1f} .. {los.max():6.1f} deg   (CDL-D tabulates ZOA 81.5)")
print(f"  walls {wall.min():6.1f} .. {wall.max():6.1f} deg")
print(f"  floor {floor.min():6.1f} .. {floor.max():6.1f} deg   (from below)")

d_nadir = np.linalg.norm(AP - np.array([2.0, 2.0, DEVICE_HEIGHT]))
d_corner = np.linalg.norm(AP - np.array([4.0, 4.0, DEVICE_HEIGHT]))
print(f"LOS range {d_nadir:.2f} .. {d_corner:.2f} m")

# --- two example positions ----------------------------------------------------
for dev in (np.array([3.0, 3.0, DEVICE_HEIGHT]), np.array([3.8, 2.0, DEVICE_HEIGHT])):
    d_los = np.linalg.norm(AP - dev)
    u_los = (AP - dev) / d_los
    print(f"\nDevice at {dev}: LOS {d_los:.2f} m, arrives from "
          f"ZOA {zenith_deg(AP - dev):.1f}, AOA {azimuth_deg(AP - dev):.1f}")
    for name, img in ap_images().items():
        v = img - dev
        d = np.linalg.norm(v)
        off_los = np.degrees(np.arccos(np.clip(u_los @ v / d, -1, 1)))
        print(f"  {name:9s} excess {1e9 * (d - d_los) / C:5.1f} ns  "
              f"ZOA {zenith_deg(v):6.1f}  AOA {azimuth_deg(v):7.1f}  "
              f"{off_los:5.1f} deg off LOS  "
              f"spreading {20 * np.log10(d_los / d):5.1f} dB")

# --- link budget: TR 38.901 Table 7.4.1-1, InH-Office LOS ---------------------
# PL = 32.4 + 17.3 log10(d3D) + 20 log10(fc), 1 m <= d3D <= 150 m, sigma_SF = 3 dB
bandwidth_hz = 20e6
noise_figure_db = 9.0                    # 3GPP UE assumption
noise_dbm = -174 + 10 * np.log10(bandwidth_hz) + noise_figure_db
print(f"\nLink budget, 20 MHz, NF {noise_figure_db:.0f} dB -> noise {noise_dbm:.1f} dBm, 0 dBi antennas")
for d in (d_nadir, d_corner):
    pl = 32.4 + 17.3 * np.log10(d) + 20 * np.log10(CARRIER_GHZ)
    for tx_dbm in (20.0, 0.0):
        print(f"  d {d:.2f} m: PL {pl:.1f} dB, Tx {tx_dbm:4.0f} dBm -> "
              f"SNR per element {tx_dbm - pl - noise_dbm:.1f} dB")

# --- far-field distance of candidate arrays ------------------------------------
lam = C / (CARRIER_GHZ * 1e9)
for label, spacing in (("4x4 at 0.50 lambda", 0.50), ("4x4 at 0.59 lambda", 0.59)):
    diag = 3 * spacing * lam * np.sqrt(2)
    print(f"\n{CARRIER_GHZ} GHz {label}: aperture diagonal {100 * diag:.1f} cm, "
          f"2D^2/lambda = {2 * diag ** 2 / lam:.2f} m")
