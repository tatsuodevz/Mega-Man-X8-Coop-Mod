// Decompile every function and save the ones whose C output matches a regex.
//   ... -postScript DecompileGrep.java <out_dir> <java_regex>
// Writes <out_dir>/<entry>_<name>.c for matches and <out_dir>/matches.txt.
//@category MMX8

import ghidra.app.decompiler.DecompInterface;
import ghidra.app.decompiler.DecompileResults;
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.Function;

import java.io.File;
import java.io.PrintWriter;
import java.nio.file.Files;
import java.util.regex.Pattern;

public class DecompileGrep extends GhidraScript {
    @Override
    protected void run() throws Exception {
        String[] args = getScriptArgs();
        File out = new File(args[0]);
        out.mkdirs();
        // "@file" reads the regex from a file: cmd.exe mangles | ( ) in arguments.
        String re = args[1].startsWith("@")
            ? Files.readString(new File(args[1].substring(1)).toPath()).trim() : args[1];
        Pattern pat = Pattern.compile(re);
        DecompInterface d = new DecompInterface();
        d.openProgram(currentProgram);
        int n = 0, hit = 0;
        try (PrintWriter idx = new PrintWriter(new File(out, "matches.txt"))) {
            for (Function f : currentProgram.getFunctionManager().getFunctions(true)) {
                n++;
                DecompileResults r = d.decompileFunction(f, 60, monitor);
                if (!r.decompileCompleted()) continue;
                String c = r.getDecompiledFunction().getC();
                java.util.regex.Matcher m = pat.matcher(c);
                if (m.find()) {
                    hit++;
                    StringBuilder found = new StringBuilder();
                    m.reset();
                    java.util.Set<String> s = new java.util.TreeSet<>();
                    while (m.find()) s.add(m.group());
                    idx.printf("%s %s %s%n", f.getEntryPoint(), f.getName(), s);
                    idx.flush();
                    Files.writeString(new File(out, f.getEntryPoint() + "_" + f.getName() + ".c").toPath(), c);
                }
            }
        }
        println("functions: " + n + " matches: " + hit);
    }
}
