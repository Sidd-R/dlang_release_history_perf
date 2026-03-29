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
