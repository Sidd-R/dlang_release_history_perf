#!/usr/bin/env bash
# DMD Release History Benchmark
# Dennis's idea: "Download the 20 or so latest releases of the D compiler, and
# let them all compile the same program. Graph how compile time, resulting binary
# size, and other metrics change over time."
#
# Usage: ./bench_releases.sh
# Requirements: curl, python3 (for plotting, optional)
# Optional: brew install gnu-time (for RSS measurement on macOS)

set -uo pipefail  # no -e: we handle errors per-release
cd "$(dirname "$0")"

WORK_DIR="./releases"
RESULTS_FILE="release_results.csv"

# Test program: uses templates + CTFE, compatible with dmd 2.100+
cat > test_program.d << 'DSRC'
import std.stdio;
import std.algorithm;
import std.range;
import std.conv;
import std.array;
import std.string;

// Template-heavy code to stress the compiler
auto transform(T)(T[] data) {
    return data
        .map!(x => cast(double)x)
        .filter!(x => x > 0)
        .map!(x => x * x)
        .array;
}

string process(string s) {
    return s.split(" ")
        .map!(w => w.toUpper)
        .join("_");
}

void main() {
    auto ints = transform([1, 2, 3, 4, 5, -1, -2]);
    auto floats = transform([1.5, 2.5, -0.5, 3.0]);
    writeln("Ints: ", ints);
    writeln("Floats: ", floats);
    writeln("Processed: ", process("hello world from dlang"));

    // CTFE
    enum pi_approx = {
        double s = 0;
        foreach (i; 0 .. 1000)
            s += (i % 2 == 0 ? 1.0 : -1.0) / (2 * i + 1);
        return s * 4;
    }();
    writefln("CTFE pi = %.10f", pi_approx);
}
DSRC

# Releases to benchmark (covering ~5 years)
RELEASES=(
    "2.100.0"
    # "2.102.0"
    "2.104.0"
    "2.106.0"
    "2.108.0"
    "2.110.0"
    "2.112.0"
)

# Detect platform
PLATFORM="$(uname -s | tr '[:upper:]' '[:lower:]')"
case "$PLATFORM" in
    darwin) OS="osx" ;;
    linux)  OS="linux" ;;
    *)      echo "Unsupported platform: $PLATFORM"; exit 1 ;;
esac

# Check for GNU time
GTIME=""
if command -v gtime &>/dev/null; then
    GTIME="gtime"
elif [ -x /usr/bin/time ] && /usr/bin/time --version 2>&1 | grep -q GNU; then
    GTIME="/usr/bin/time"
fi

mkdir -p "$WORK_DIR"
echo "release,compile_time_s,binary_size_bytes,max_rss_kb" > "$RESULTS_FILE"

for ver in "${RELEASES[@]}"; do
    echo "=== dmd $ver ==="

    DMD_DIR="$WORK_DIR/dmd-$ver"
    TARBALL="$WORK_DIR/dmd.$ver.$OS.tar.xz"

    # Download if not already cached
    if [ ! -d "$DMD_DIR" ]; then
        URL="https://downloads.dlang.org/releases/2.x/$ver/dmd.$ver.$OS.tar.xz"
        echo "  Downloading from $URL ..."
        if curl -fSL --connect-timeout 30 --max-time 300 -o "$TARBALL" "$URL"; then
            mkdir -p "$DMD_DIR"
            tar xf "$TARBALL" -C "$DMD_DIR" --strip-components=1
            rm -f "$TARBALL"
            echo "  Extracted OK"
        else
            echo "  Download failed, skipping $ver"
            continue
        fi
    else
        echo "  Using cached"
    fi

    # Find the dmd binary
    # DMD_BIN=$(find "$DMD_DIR" -name "dmd" -type f 2>/dev/null | head -1)
    DMD_BIN="$DMD_DIR/osx/bin/dmd"

    echo "  Compiler: $("$DMD_BIN" --version 2>&1 | head -1 || echo 'unknown')"

    OUTPUT_BIN="./test_output_${ver}"
    rm -f "$OUTPUT_BIN" "${OUTPUT_BIN}.o"

    compile_s="FAIL"
    max_rss="N/A"
    bin_size=0

    if [ -n "$GTIME" ]; then
        # GNU time: get wall clock + RSS
        TIME_LOG=$(mktemp)
        if "$GTIME" -v -o "$TIME_LOG" "$DMD_BIN" -of="$OUTPUT_BIN" test_program.d 2>/dev/null; then
            wall_time=$(grep "wall clock" "$TIME_LOG" | awk '{print $NF}')
            max_rss=$(grep "Maximum resident" "$TIME_LOG" | awk '{print $NF}')

            # Convert wall time (h:mm:ss or m:ss.ss) to seconds
            compile_s=$(python3 -c "
t = '$wall_time'
parts = t.split(':')
if len(parts) == 3:
    s = int(parts[0])*3600 + int(parts[1])*60 + float(parts[2])
elif len(parts) == 2:
    s = int(parts[0])*60 + float(parts[1])
else:
    s = float(parts[0])
print(f'{s:.3f}')
" 2>/dev/null || echo "N/A")
        else
            echo "  Compilation failed"
        fi
        rm -f "$TIME_LOG"
    else
        # Bash time fallback: measure 3 runs, take median-ish (second value)
        times_collected=()
        for run in 1; do
            rm -f "$OUTPUT_BIN" "${OUTPUT_BIN}.o"
            t_out=$( { TIMEFORMAT='%R'; time "$DMD_BIN" -of="$OUTPUT_BIN" test_program.d 2>/dev/null ; } 2>&1 | tail -1 )
            if [ $? -eq 0 ] || [ -f "$OUTPUT_BIN" ]; then
                times_collected+=("$t_out")
            fi
        done

        if [ ${#times_collected[@]} -gt 0 ]; then
            # Pick the middle value (or first if only one)
            compile_s=$(printf '%s\n' "${times_collected[@]}" | sort -n | sed -n "$((( ${#times_collected[@]} + 1 ) / 2))p")
        else
            echo "  Compilation failed"
        fi
    fi

    # Binary size
    if [ -f "$OUTPUT_BIN" ]; then
        bin_size=$(stat -f%z "$OUTPUT_BIN" 2>/dev/null || stat -c%s "$OUTPUT_BIN" 2>/dev/null || echo "0")
    fi

    echo "  Compile time: ${compile_s}s | Binary: ${bin_size} bytes | RSS: ${max_rss}"
    echo "$ver,$compile_s,$bin_size,$max_rss" >> "$RESULTS_FILE"

    rm -f "$OUTPUT_BIN" "${OUTPUT_BIN}.o"
    echo ""
done

echo "Results saved to $RESULTS_FILE"
echo ""
column -t -s, < "$RESULTS_FILE"
echo ""

# Generate plot if matplotlib is available
if python3 -c "import matplotlib" 2>/dev/null; then
    echo "Generating plot..."
    python3 plot_results.py
else
    echo "Install matplotlib to generate plots: pip3 install matplotlib"
    echo "Then run: python3 plot_results.py"
fi
