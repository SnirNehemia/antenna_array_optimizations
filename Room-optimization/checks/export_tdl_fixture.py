"""
Exports the customer's power-delay profiles as the ground truth for the
MATLAB port (Room-optimization R1, gate G1).

Imports the customer's tdl_room_channel.py UNMODIFIED from customer_docs/ and
writes, for every case the study uses, the profile its tdl_profile() returns.
The MATLAB function cdl_profile.m must reproduce these to round-off.

Run:  python -I checks/export_tdl_fixture.py <path to tdl_room_channel.py> <output csv>
"""
import csv
import importlib.util
import sys

# Cases: (model, delay spread [ns], K-factor [dB] or None).
# LOS: the nominal case plus the customer's sensitivity set (DS 5/15, K 3/11).
# NLOS: CDL/TDL-A at the nominal 10 ns (the blocked-LOS test).
CASES = [
    ("D", 10.0, 7.0),
    ("D", 5.0, 7.0),
    ("D", 15.0, 7.0),
    ("D", 10.0, 3.0),
    ("D", 10.0, 11.0),
    ("A", 10.0, None),
]


def load_customer_module(path):
    """Import the customer's generator from an explicit file path.

    Args:
        path (str): Path to tdl_room_channel.py.

    Returns:
        module: The imported module.
    """
    spec = importlib.util.spec_from_file_location("tdl_room_channel", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main():
    module_path, output_path = sys.argv[1], sys.argv[2]
    customer = load_customer_module(module_path)
    with open(output_path, "w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["model", "ds_ns", "k_db", "tap", "delay_ns", "power_lin", "is_los"])
        for model, ds_ns, k_db in CASES:
            delays_ns, powers_lin, is_los = customer.tdl_profile(model, ds_ns, k_db)
            for tap, (delay, power, los) in enumerate(zip(delays_ns, powers_lin, is_los), 1):
                writer.writerow([model, ds_ns, "" if k_db is None else k_db, tap,
                                 repr(float(delay)), repr(float(power)), int(los)])
    print(f"wrote {len(CASES)} profiles to {output_path}")


if __name__ == "__main__":
    main()
