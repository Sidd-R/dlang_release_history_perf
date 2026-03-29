#!/usr/bin/env python3
"""Plot dmd release benchmark results.

Reads release_results.csv and produces a dual-axis chart:
  - Left axis: compile time (seconds)
  - Right axis: binary size (KB)

Output: release_trends.png
"""
import csv
import sys

try:
    import matplotlib.pyplot as plt
    import matplotlib.ticker as ticker
except ImportError:
    print("matplotlib not installed. Run: pip3 install matplotlib")
    sys.exit(1)

def main():
    releases = []
    times = []
    sizes = []
    rss = []

    with open("release_results.csv") as f:
        reader = csv.DictReader(f)
        for row in reader:
            releases.append(row["release"])
            try:
                times.append(float(row["compile_time_s"]))
            except (ValueError, KeyError):
                times.append(0)
            try:
                sizes.append(int(row["binary_size_bytes"]) / 1024)  # KB
            except (ValueError, KeyError):
                sizes.append(0)
            try:
                rss.append(int(row["max_rss_kb"]) / 1024)  # MB
            except (ValueError, KeyError):
                rss.append(0)

    if not releases:
        print("No data found in release_results.csv")
        return

    fig, ax1 = plt.subplots(figsize=(14, 6))

    # Compile time
    color1 = "#2563eb"
    ax1.set_xlabel("DMD Release")
    ax1.set_ylabel("Compile Time (s)", color=color1)
    line1 = ax1.plot(releases, times, "o-", color=color1, linewidth=2,
                     markersize=6, label="Compile Time")
    ax1.tick_params(axis="y", labelcolor=color1)
    ax1.set_xticklabels(releases, rotation=45, ha="right")

    # Binary size on right axis
    ax2 = ax1.twinx()
    color2 = "#dc2626"
    ax2.set_ylabel("Binary Size (KB)", color=color2)
    line2 = ax2.plot(releases, sizes, "s--", color=color2, linewidth=2,
                     markersize=6, label="Binary Size")
    ax2.tick_params(axis="y", labelcolor=color2)

    # Combined legend
    lines = line1 + line2
    labels = [l.get_label() for l in lines]
    ax1.legend(lines, labels, loc="upper left")

    ax1.set_title("DMD Compiler Performance Across Releases")
    ax1.grid(True, alpha=0.3)
    fig.tight_layout()

    plt.savefig("release_trends.png", dpi=150)
    print("Plot saved to release_trends.png")

    # Also create an RSS plot if data is available
    if any(r > 0 for r in rss):
        fig2, ax3 = plt.subplots(figsize=(14, 4))
        ax3.bar(releases, rss, color="#16a34a", alpha=0.8)
        ax3.set_xlabel("DMD Release")
        ax3.set_ylabel("Peak Memory (MB)")
        ax3.set_title("Compiler Peak Memory Usage Across Releases")
        ax3.set_xticklabels(releases, rotation=45, ha="right")
        ax3.grid(True, alpha=0.3, axis="y")
        fig2.tight_layout()
        plt.savefig("release_memory.png", dpi=150)
        print("Memory plot saved to release_memory.png")

if __name__ == "__main__":
    main()
